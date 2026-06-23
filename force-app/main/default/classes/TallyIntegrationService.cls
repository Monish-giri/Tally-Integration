public with sharing class TallyIntegrationService {
    
    public class TallyConfigException extends Exception {}
    
    // Hard-coded list of tacgroups to sync from Tally
    public static final List<String> TAC_GROUPS = new List<String>{
        'Debtors - Ajeesh - Kollam',
            'Debtors - Ajeesh - Tvm',
            'Debtors - Arjun Sreedhar',
            'Debtors - Arun',
            'Debtors - Dhanesh - Calicut',
            'Debtors - Dhanesh - Kannur',
            'Debtors - Dhanesh - Kasargod',
            'Debtors - Junaid - Kozhikode',
            'Debtors - Junaid - Malappuram',
            'Debtors - Kesavankutty',
            'Debtors - Martin EKM',
            'Debtors - Nagaraj',
            'Debtors - Nazrul',
            'Debtors - Outside Kerala',
            'Debtors - Satheesh',
            'Debtors - Sijo Ekm',
            'Debtors - Vishnu - Palakkad',
            'Debtors - Vishnu Thrissur'
            };
                
                // Safely convert various numeric representations to Decimal
                private static Decimal toDecimal(Object value) {
                    if (value == null) return 0;
                    if (value instanceof Decimal) return (Decimal) value;
                    if (value instanceof Integer) return Decimal.valueOf((Integer) value);
                    if (value instanceof Long) return Decimal.valueOf((Long) value);
                    String s = String.valueOf(value);
                    if (String.isBlank(s)) return 0;
                    try {
                        return Decimal.valueOf(s);
                    } catch (Exception e) {
                        return 0;
                    }
                }
    
    // Get org-level config from custom setting Tally_Integration_Settings__c
    private static Tally_Integration_Settings__c getConfig() {
        Tally_Integration_Settings__c cfg = Tally_Integration_Settings__c.getOrgDefaults();
        if (cfg == null) {
            throw new TallyConfigException('Tally Integration Settings (org default) not configured.');
        }
        return cfg;
    }
    
    // Authenticate and return key
    public static String authenticate() {
        Tally_Integration_Settings__c cfg = getConfig();
        
        TallyAuthDTO.AuthRequest reqBody = new TallyAuthDTO.AuthRequest();
        reqBody.client_id = cfg.Client_Id__c;
        reqBody.username  = cfg.Username__c;
        reqBody.password  = cfg.Password__c;
        reqBody.ver       = cfg.Version__c;
        
        Http http = new Http();
        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Auth_URL__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(reqBody));
        
        HttpResponse res = http.send(req);
        if (res.getStatusCode() != 200) {
            throw new CalloutException('Auth failed. Status: ' + res.getStatus() + ' body: ' + res.getBody());
        }
        
        TallyAuthDTO.AuthResponse authRes =
            (TallyAuthDTO.AuthResponse) JSON.deserialize(res.getBody(), TallyAuthDTO.AuthResponse.class);
        
        if (authRes == null || String.isBlank(authRes.key)) {
            throw new CalloutException('Auth response does not contain key. Body: ' + res.getBody());
        }
        return authRes.key;
    }
    
    // Fetch account_heads for a single tacgroup
    public static List<TallyAccountHeadsDTO.AccountHeadItem> fetchAccountHeads(String key, String tacgroup) {
        Tally_Integration_Settings__c cfg = getConfig();
        
        TallyAccountHeadsDTO.AccountHeadRequest body = new TallyAccountHeadsDTO.AccountHeadRequest();
        body.key      = key;
        body.clientid = cfg.Client_Id__c;
        body.tacgroup = tacgroup;
        
        Http http = new Http();
        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Account_Heads_URL__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(body));
        
        HttpResponse res = http.send(req);
        if (res.getStatusCode() != 200) {
            throw new CalloutException('Account heads call failed. Status: ' + res.getStatus() + ' body: ' + res.getBody());
        }
        
        TallyAccountHeadsDTO.AccountHeadResponse parsed =
            (TallyAccountHeadsDTO.AccountHeadResponse) JSON.deserialize(res.getBody(), TallyAccountHeadsDTO.AccountHeadResponse.class);
        
        if (parsed == null || parsed.account_head == null) {
            return new List<TallyAccountHeadsDTO.AccountHeadItem>();
        }
        return parsed.account_head;
    }
    
    // Build Account sObjects from API items
    public static List<Account> buildAccountsFromItems(List<TallyAccountHeadsDTO.AccountHeadItem> items) {
        // Ensure only one Account per taccode; ignore duplicate firm IDs (51, 111, etc.)
        List<Account> accountsToUpsert = new List<Account>();
        Set<String> seenTacCodes = new Set<String>();
        
        for (TallyAccountHeadsDTO.AccountHeadItem ah : items) {
            if (ah == null) continue;
            
            String tacCodeKey = String.valueOf(ah.taccode);
            if (seenTacCodes.contains(tacCodeKey)) {
                // Already created an Account for this taccode; skip duplicates
                continue;
            }
            seenTacCodes.add(tacCodeKey);
            
            // External ID: one per taccode
            String externalId = tacCodeKey;
            
            Account acc = new Account();
            acc.Tally_External_Id__c   = externalId;
            acc.Name                   = ah.achead;
            acc.Tally_TAC_Group__c     = ah.tacgroup;
            acc.Tally_Client_Id__c     = ah.clientid;
            acc.Tally_TAC_Code__c      = ah.taccode;
            acc.GSTIN__c               = ah.gstin;
            // Do not touch standard address fields; keep everything in custom field
            acc.Tally_Party_Address__c = ah.partyaddress;
            
            accountsToUpsert.add(acc);
        }
        return accountsToUpsert;
    }
    
    // Fetch ALL invoices from the sales API (no date range)
    public static List<TallySalesDTO.Invoice> fetchAllSales() {
        Tally_Integration_Settings__c cfg = getConfig();
        String key = authenticate();
        
        Map<String, Object> body = new Map<String, Object>();
        body.put('key', key);
        body.put('clientid', cfg.Client_Id__c);
        
        Http http = new Http();
        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Sales_URL__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(body));
        
        HttpResponse res = http.send(req);
        if (res.getStatusCode() != 200) {
            throw new CalloutException('Sales API call failed. Status: ' + res.getStatus() + ' body: ' + res.getBody());
        }
        
        // Response shape: { "tsales": [ { ... }, { ... } ] }
        TallySalesDTO.SalesResponse wrapper =
            (TallySalesDTO.SalesResponse) JSON.deserialize(res.getBody(), TallySalesDTO.SalesResponse.class);
        
        if (wrapper == null || wrapper.tsales == null) {
            return new List<TallySalesDTO.Invoice>();
        }
        return wrapper.tsales;
    }
    
    // Build Invoice__c records from sales invoices
    public static List<Invoice__c> buildInvoices(List<TallySalesDTO.Invoice> sales) {
        List<Invoice__c> invoicesToUpsert = new List<Invoice__c>();
        if (sales == null || sales.isEmpty()) return invoicesToUpsert;
        
        // Map GSTIN -> Account.Id
        Set<String> gstins = new Set<String>();
        for (TallySalesDTO.Invoice inv : sales) {
            if (inv != null && !String.isBlank(inv.partygstin)) {
                gstins.add(inv.partygstin);
            }
        }
        
        Map<String, Account> gstinToAccount = new Map<String, Account>();
        if (!gstins.isEmpty()) {
            for (Account a : [
                SELECT Id, GSTIN__c
                FROM Account
                WHERE GSTIN__c IN :gstins
            ]) {
                if (!String.isBlank(a.GSTIN__c)) {
                    gstinToAccount.put(a.GSTIN__c, a);
                }
            }
        }
        
        for (TallySalesDTO.Invoice inv : sales) {
            if (inv == null) continue;
            
            Invoice__c invoice = new Invoice__c();
            
            // Use tvoucherid__c as external id for upsert (field is Text)
            invoice.tvoucherid__c   = inv.tvoucherid != null ? String.valueOf(inv.tvoucherid) : null;
            invoice.tvoucherno__c   = inv.tvoucherno;
            invoice.tvouchertype__c = inv.tvouchertype;
            
            if (!String.isBlank(inv.tvoucherdate)) {
                try {
                    invoice.Invoice_Date__c = Date.valueOf(inv.tvoucherdate);
                } catch (Exception e) {
                    // ignore parse errors
                }
            }
            
            // Total_Amount__c = sum of ledgerdetails.amount
            Decimal totalAmount = 0;
            if (!String.isBlank(inv.ledgerdetails)) {
                try {
                    // ledgerdetails is a JSON string: "[{...},{...}]"
                    List<Object> rawList = (List<Object>) JSON.deserializeUntyped(inv.ledgerdetails);
                    for (Object o : rawList) {
                        if (o instanceof Map<String, Object>) {
                            Map<String, Object> m = (Map<String, Object>) o;
                            Object amt = m.get('amount');
                            totalAmount += toDecimal(amt);
                        }
                    }
                } catch (Exception e) {
                    // ignore parse errors, leave totalAmount as 0
                }
            }
            invoice.Total_Amount__c = totalAmount;
            
            // Link to Account by GSTIN
            if (!String.isBlank(inv.partygstin) && gstinToAccount.containsKey(inv.partygstin)) {
                invoice.Account_Name__c = gstinToAccount.get(inv.partygstin).Id;
            }
            
            invoicesToUpsert.add(invoice);
        }
        
        return invoicesToUpsert;
    }
    
    // Build Invoice_Items__c records from invoices and their line items
    public static List<Invoice_Items__c> buildInvoiceItems(
        List<Invoice__c> invoiceRecords,
        List<TallySalesDTO.Invoice> sales
    ) {
        List<Invoice_Items__c> itemsToInsert = new List<Invoice_Items__c>();
        if (invoiceRecords == null || invoiceRecords.isEmpty()) return itemsToInsert;
        if (sales == null || sales.isEmpty()) return itemsToInsert;
        
        // Map tvoucherid (String) -> Invoice__c.Id
        Map<String, Id> tvoucherIdToInvoiceId = new Map<String, Id>();
        for (Invoice__c invRec : invoiceRecords) {
            if (invRec.tvoucherid__c != null) {
                tvoucherIdToInvoiceId.put(invRec.tvoucherid__c, invRec.Id);
            }
        }
        
        // Collect all itemcodes (as String, to match Product__c.ItemCode__c)
        Set<String> itemCodes = new Set<String>();
        for (TallySalesDTO.Invoice inv : sales) {
            if (inv == null || inv.invoicedetails == null) continue;
            for (TallySalesDTO.InvoiceItem it : inv.invoicedetails) {
                if (it != null && it.itemcode != null) {
                    itemCodes.add(String.valueOf(it.itemcode));
                }
            }
        }
        
        // Map itemcode (String) -> Product__c.Id
        Map<String, Id> itemCodeToProductId = new Map<String, Id>();
        if (!itemCodes.isEmpty()) {
            for (Product__c p : [
                SELECT Id, ItemCode__c
                FROM Product__c
                WHERE ItemCode__c IN :itemCodes
            ]) {
                if (p.ItemCode__c != null) {
                    itemCodeToProductId.put(p.ItemCode__c, p.Id);
                }
            }
        }
        
        // Build items
        for (TallySalesDTO.Invoice inv : sales) {
            if (inv == null || inv.invoicedetails == null) continue;
            String tvIdKey = inv.tvoucherid != null ? String.valueOf(inv.tvoucherid) : null;
            if (tvIdKey == null || !tvoucherIdToInvoiceId.containsKey(tvIdKey)) {
                continue; // no parent invoice
            }
            Id parentInvoiceId = tvoucherIdToInvoiceId.get(tvIdKey);
            
            for (TallySalesDTO.InvoiceItem it : inv.invoicedetails) {
                if (it == null) continue;
                
                Invoice_Items__c item = new Invoice_Items__c();
                item.Invoice__c = parentInvoiceId;
                
                item.Price__c    = toDecimal(it.rate);
                item.Quantity__c = toDecimal(it.qty);
                
                // Total = taxablevalue + cgstamount + sgstamount
                Decimal taxable   = toDecimal(it.taxablevalue);
                Decimal cgstAmt   = toDecimal(it.cgstamount);
                Decimal sgstAmt   = toDecimal(it.sgstamount);
                item.Total_Price__c = taxable + cgstAmt + sgstAmt;
                
                if (it.itemcode != null) {
                    String codeKey = String.valueOf(it.itemcode);
                    if (itemCodeToProductId.containsKey(codeKey)) {
                        item.Product_Name__c = itemCodeToProductId.get(codeKey);
                    }
                }
                
                // Skip items that don't have a matching Product__c
                if (item.Product_Name__c == null) {
                    continue;
                }
                
                itemsToInsert.add(item);
            }
        }
        
        return itemsToInsert;
    }
    
    //01-04-2026
   public static List<TallyVoucherDTO.Voucher> fetchVouchers() {

    Tally_Integration_Settings__c cfg = getConfig();
    String key = authenticate();

    Map<String, Object> body = new Map<String, Object>();
    body.put('key', key);
    body.put('clientid', cfg.Client_Id__c);

    System.debug('Request Body Sent to Voucher API: ' + JSON.serialize(body));

    HttpRequest req = new HttpRequest();
    req.setEndpoint(cfg.Voucher_Url__c); 
    req.setMethod('POST');
    req.setHeader('Content-Type', 'application/json');
    req.setBody(JSON.serialize(body));

    Http http = new Http();
    HttpResponse res = http.send(req);

    System.debug('Voucher API Status Code: ' + res.getStatusCode());
    System.debug('Voucher API Response: ' + res.getBody());

    if (res.getStatusCode() != 200) {
        throw new CalloutException('Voucher API failed: ' + res.getBody());
    }

    TallyVoucherDTO.VoucherResponse wrapper =
        (TallyVoucherDTO.VoucherResponse) JSON.deserialize(
            res.getBody(),
            TallyVoucherDTO.VoucherResponse.class
        );

    if (wrapper == null || wrapper.tvouchers == null) {
        System.debug('No vouchers received from Tally.');
        return new List<TallyVoucherDTO.Voucher>();
    }

    System.debug('Total Vouchers Received from Tally: ' + wrapper.tvouchers.size());

    // Count actual payment entries
    Integer paymentCount = 0;

    for (TallyVoucherDTO.Voucher v : wrapper.tvouchers) {
        if (v != null && v.voucherdetails != null) {
            for (TallyVoucherDTO.VoucherDetail d : v.voucherdetails) {
                if (d != null &&
                    !String.isBlank(d.partygstin) &&
                    d.isdeemedpositive == 'No') {

                    paymentCount++;
                    System.debug(
                        'Payment Found -> Voucher ID: ' + v.tvoucherid +
                        ', GSTIN: ' + d.partygstin +
                        ', Amount: ' + d.amount
                    );
                }
            }
        }
    }

    System.debug('Total Payments Identified from Tally: ' + paymentCount);

    return wrapper.tvouchers;
}
    
    
    //Create payment records 
    private static List<Payment__c> buildPayments(List<TallyVoucherDTO.Voucher> vouchers) {

    List<Payment__c> records = new List<Payment__c>();
    if (vouchers == null || vouchers.isEmpty()) {
        return records;
    }

    // Collect GSTINs
    Set<String> gstins = new Set<String>();
    for (TallyVoucherDTO.Voucher v : vouchers) {
        if (v == null || v.voucherdetails == null) continue;

        for (TallyVoucherDTO.VoucherDetail d : v.voucherdetails) {
            if (d != null &&
                !String.isBlank(d.partygstin) &&
                d.isdeemedpositive == 'No') {
                gstins.add(d.partygstin);
            }
        }
    }

    // Map GSTIN → Account
    Map<String, Account> gstinToAccount = new Map<String, Account>();
    if (!gstins.isEmpty()) {
        for (Account acc : [
            SELECT Id, GSTIN__c
            FROM Account
            WHERE GSTIN__c IN :gstins
        ]) {
            gstinToAccount.put(acc.GSTIN__c, acc);
        }
    }

    // Track duplicates within the same transaction
    Set<String> processedIds = new Set<String>();

    // Build Payment records
    for (TallyVoucherDTO.Voucher v : vouchers) {
        if (v == null || v.voucherdetails == null) continue;

        for (TallyVoucherDTO.VoucherDetail d : v.voucherdetails) {

            // Only process customer payment entries
            if (d == null ||
                String.isBlank(d.partygstin) ||
                d.isdeemedpositive != 'No') {
                continue;
            }

            String externalId = String.valueOf(v.tvoucherid);

            if (processedIds.contains(externalId)) {
                continue;
            }
            processedIds.add(externalId);

            Payment__c p = new Payment__c();

            // External ID to prevent duplicates
            p.Voucher_Id__c = externalId;

            // Amount
            p.Amount__c = d.amount;

            // Payment Date from tvoucherdate
            if (!String.isBlank(v.tvoucherdate)) {
                try {
                    p.Payment_Date__c = Date.valueOf(v.tvoucherdate);
                } catch (Exception e) {
                    System.debug('Invalid date: ' + v.tvoucherdate);
                }
            }

            // Account Mapping via GSTIN
            if (gstinToAccount.containsKey(d.partygstin)) {
                p.Account__c = gstinToAccount.get(d.partygstin).Id;
            }

            records.add(p);
        }
    }

    return records;
}//01-04-2026
    // 01-04-2026
   @future(callout=true)
public static void syncPaymentsFromVouchersAsync() {

    List<TallyVoucherDTO.Voucher> vouchers = fetchVouchers();
    if (vouchers.isEmpty()) return;

    List<Payment__c> records = buildPayments(vouchers);
    System.debug('Payments to Upsert: ' + records.size());

    if (!records.isEmpty()) {
        upsert records Voucher_Id__c;
    }
}
    
    //01-04-2026
    public static void testPaymentSync(){
        
        List<TallyVoucherDTO.Voucher> vouchers = fetchVouchers();
        
        System.debug('Vouchers: ' + vouchers);
        
        List<Payment__c> records = buildPayments(vouchers);
        
        System.debug('Payments to insert: ' + records);
        
        insert records;
    }
    
    
    // Main method: sync all allowed tacgroups into Accounts
    @future(callout=true)
    public static void syncAllTacGroupsAsync() {
        syncAllTacGroups();
    }
    
    // Core logic (synchronous, for tests and future method)
    @TestVisible
    private static void syncAllTacGroups() {
        if (TAC_GROUPS.isEmpty()) {
            return;
        }
        
        String key = authenticate();
        List<Account> allAccountsToUpsert = new List<Account>();
        
        for (String tacgroup : TAC_GROUPS) {
            List<TallyAccountHeadsDTO.AccountHeadItem> items = fetchAccountHeads(key, tacgroup);
            allAccountsToUpsert.addAll(buildAccountsFromItems(items));
        }
        
        if (!allAccountsToUpsert.isEmpty()) {
            upsert allAccountsToUpsert Tally_External_Id__c;
        }
    }
    
    // Public entry point to sync ALL invoices (no date filter)
    @future(callout=true)
    public static void syncAllInvoicesAsync() {
        List<TallySalesDTO.Invoice> sales = fetchAllSales();
        if (sales.isEmpty()) return;
        
        List<Invoice__c> invoicesToUpsert = buildInvoices(sales);
        if (!invoicesToUpsert.isEmpty()) {
            upsert invoicesToUpsert tvoucherid__c;
        }
        
        Set<String> tvoucherIds = new Set<String>();
        for (TallySalesDTO.Invoice inv : sales) {
            if (inv != null && inv.tvoucherid != null) {
                tvoucherIds.add(String.valueOf(inv.tvoucherid));
            }
        }
        
        List<Invoice__c> storedInvoices = new List<Invoice__c>();
        if (!tvoucherIds.isEmpty()) {
            storedInvoices = [
                SELECT Id, tvoucherid__c
                FROM Invoice__c
                WHERE tvoucherid__c IN :tvoucherIds
            ];
        }
        
        if (storedInvoices.isEmpty()) return;
        
        List<Invoice_Items__c> itemsToInsert = buildInvoiceItems(storedInvoices, sales);
        if (!itemsToInsert.isEmpty()) {
            insert itemsToInsert;
        }
    }
}