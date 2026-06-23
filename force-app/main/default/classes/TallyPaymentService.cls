public class TallyPaymentService 
{
    public static List<TallyVoucherDTO.Voucher> fetchVouchers() 
    {
        System.debug('=== START fetchVouchers ===');
        Tally_Integration_Settings__c cfg = getConfig();
        System.debug('Config: ' + cfg);
        
        if (cfg == null) 
        {
            throw new CalloutException('Tally configuration missing');
        }
        
        if (String.isBlank(cfg.Voucher_Url__c)) 
        {
            throw new CalloutException('Voucher URL is missing in config');
        }
        
        String key = authenticate();
        
        System.debug('Auth Key: ' + key);
        
        Map<String, Object> body = new Map<String, Object>();
        body.put('key', key);
        body.put('clientid', cfg.Client_Id__c);
        
        String requestBody = JSON.serialize(body);
        System.debug('Voucher Request Body: ' + requestBody);
        
        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Voucher_Url__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(20000);
        req.setBody(requestBody);
        
        Http http = new Http();
        HttpResponse res = http.send(req);
        
        System.debug('Voucher Response Status: ' + res.getStatusCode());
        System.debug('Voucher Response Body: ' + res.getBody());
        
        if (res.getStatusCode() != 200) 
        {
            throw new CalloutException('Voucher API failed: ' + res.getBody());
        }
        
        TallyVoucherDTO.VoucherResponse wrapper =
            (TallyVoucherDTO.VoucherResponse) JSON.deserialize(
                res.getBody(),
                TallyVoucherDTO.VoucherResponse.class
            );
        
        if (wrapper == null || wrapper.tvouchers == null) 
        {
            System.debug('No vouchers found in response');
            return new List<TallyVoucherDTO.Voucher>();
        }
        
        System.debug('Number of vouchers fetched: ' + wrapper.tvouchers.size());
        System.debug('=== END fetchVouchers ===');
        
        return wrapper.tvouchers;
    }
    
    private static Tally_Integration_Settings__c getConfig() 
    {
        return [
            SELECT Client_Id__c, 
            Voucher_Url__c,
            Username__c,
            Password__c,
            Auth_URL__c,
            Version__c
            FROM Tally_Integration_Settings__c
            LIMIT 1
        ];
    }
    
    public static String authenticate() 
    {
        
        System.debug('=== START authenticate ===');
        
        Tally_Integration_Settings__c cfg = getConfig();
        
        System.debug('Auth Config: ' + cfg);
        
        if (cfg == null) 
        {
            throw new CalloutException('Tally configuration is missing');
        }
        
        if (String.isBlank(cfg.Username__c) || 
            String.isBlank(cfg.Password__c) || 
            String.isBlank(cfg.Auth_URL__c)) 
        {
            throw new CalloutException('Missing authentication configuration values');
        }
        
        TallyAuthDTO.AuthRequest reqBody = new TallyAuthDTO.AuthRequest();
        reqBody.client_id = cfg.Client_Id__c;
        reqBody.username  = cfg.Username__c;
        reqBody.password  = cfg.Password__c;
        reqBody.ver       = cfg.Version__c;
        
        String requestBody = JSON.serialize(reqBody);
        System.debug('Auth Request Body: ' + requestBody);
        
        Http http = new Http();
        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Auth_URL__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(20000);
        req.setBody(requestBody);
        
        HttpResponse res = http.send(req);
        
        System.debug('Auth Response Status: ' + res.getStatusCode());
        System.debug('Auth Response Body: ' + res.getBody());
        
        if (res.getStatusCode() != 200) 
        {
            throw new CalloutException(
                'Auth failed. StatusCode: ' + res.getStatusCode() + 
                ' Body: ' + res.getBody()
            );
        }
        
        TallyAuthDTO.AuthResponse authRes =
            (TallyAuthDTO.AuthResponse) JSON.deserialize(
                res.getBody(),
                TallyAuthDTO.AuthResponse.class
            );
        
        System.debug('Parsed Auth Response: ' + authRes);
        
        if (authRes == null) 
        {
            throw new CalloutException('Auth response is null');
        }
        
        if (authRes == null || String.isBlank(authRes.key)) 
        {
            throw new CalloutException('Auth failed: No key returned');
        }
        
        //Check response based on message 
        if (authRes.msg != null && authRes.msg.toLowerCase() != 'success') 
        {
            throw new CalloutException('Auth API Error: ' + authRes.msg);
        }
        
        if (String.isBlank(authRes.key)) 
        {
            throw new CalloutException('Auth key missing in response');
        }
        
        System.debug('Auth Key Retrieved: ' + authRes.key);
        System.debug('=== END authenticate ===');
        
        return authRes.key;
    }
    
    public static List<Payment__c> buildPayments(List<TallyVoucherDTO.Voucher> vouchers) 
    {
        System.debug('=== START buildPayments ===');
        
        List<Payment__c> records = new List<Payment__c>();
        
        if (vouchers == null || vouchers.isEmpty()) 
        {
            System.debug('No vouchers received');
            return records;
        }
        
        //Collect GSTINs
        Set<String> gstins = new Set<String>();
        
        for (TallyVoucherDTO.Voucher v : vouchers) 
        {
            if (v == null || v.voucherdetails == null) continue;
            
            for (TallyVoucherDTO.VoucherDetail d : v.voucherdetails) 
            {
                if (d != null && !String.isBlank(d.partygstin)) 
                {
                    gstins.add(d.partygstin);
                }
            }
        }
        
        System.debug('Collected GSTINs: ' + gstins);
        
        //Query Accounts
        Map<String, Account> gstinToAccount = new Map<String, Account>();
        
        if (!gstins.isEmpty()) 
        {
            for (Account a : [
                SELECT Id, GSTIN__c
                FROM Account
                WHERE GSTIN__c IN :gstins
            ]) 
            {
                gstinToAccount.put(a.GSTIN__c, a);
            }
        }
        
        System.debug('GSTIN to Account Map: ' + gstinToAccount);
        
        //Build Payments
        for (TallyVoucherDTO.Voucher v : vouchers) 
        {
            
            if (v == null || v.voucherdetails == null) continue;
            
            Integer index = 0;
            
            for (TallyVoucherDTO.VoucherDetail d : v.voucherdetails) 
            {
                
                if (d == null) continue;
                
                //Get records Only with GSTIN 
                if (String.isBlank(d.partygstin)) 
                {
                    System.debug('Skipping record without GSTIN');
                    continue;
                }
                
                Payment__c p = new Payment__c();
                
                p.Voucher_Id__c = String.valueOf(v.tvoucherid) + '-' + index;
                index++;
                
                p.Amount__c = d.amount;
                
                //Account Mapping
                if (gstinToAccount.containsKey(d.partygstin)) 
                {
                    p.Account__c = gstinToAccount.get(d.partygstin).Id;
                } else {
                    System.debug('No Account found for GSTIN: ' + d.partygstin);
                }
                
                System.debug('Created Payment Record: ' + p);
                
                records.add(p);
            }
        }
        
        System.debug('Total Payments Built: ' + records.size());
        System.debug('=== END buildPayments ===');
        
        return records;
    }
    
    public static void syncPayments()
    {
        
        System.debug('=== START syncPayments ===');
        
        //Fetch data
        List<TallyVoucherDTO.Voucher> vouchers = fetchVouchers();
        
        if (vouchers.isEmpty()) 
        {
            System.debug('No vouchers fetched');
            return;
        }
        
        //Build records
        List<Payment__c> records = buildPayments(vouchers);
        
        if (records.isEmpty()) 
        {
            System.debug('No payment records built');
            return;
        }
        
        //Step 3: Collect IDs
        Set<String> extIds = new Set<String>();
        
        for (Payment__c p : records) 
        {
            if (!String.isBlank(p.Voucher_Id__c))
            {
                extIds.add(p.Voucher_Id__c);
            }
        }
        
        //Query existing
        Map<String, Payment__c> existingMap = new Map<String, Payment__c>();
        
        for (Payment__c p : [
            SELECT Id, Voucher_Id__c
            FROM Payment__c
            WHERE Voucher_Id__c IN :extIds
        ]) 
        {
            existingMap.put(p.Voucher_Id__c, p);
        }
        
        //Filter new
        List<Payment__c> toInsert = new List<Payment__c>();
        
        for (Payment__c p : records) 
        {
            if (!existingMap.containsKey(p.Voucher_Id__c)) 
            {
                toInsert.add(p);
            }
        }
        
        //Insert
        if (!toInsert.isEmpty()) 
        {
            insert toInsert;
        }
        
        System.debug('=== END syncPayments ===');
    }
}