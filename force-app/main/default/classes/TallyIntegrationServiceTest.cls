@isTest
public class TallyIntegrationServiceTest {
    
    /*-----------------------------------------------------------
* Test Setup: Creates configuration and master data
*----------------------------------------------------------*/
    @TestSetup
    static void setupData() {
        // Create Hierarchy Custom Setting
        insert new Tally_Integration_Settings__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Client_Id__c = 'BEST_HMS',
            Username__c = 'testuser',
            Password__c = 'testpass',
            Version__c = '1.0',
            Auth_URL__c = 'https://test.com/auth',
            Sales_URL__c = 'https://test.com/sales',
            Voucher_Url__c = 'https://test.com/voucher',
            Account_Heads_URL__c = 'https://test.com/accountheads'
        );
        
        // Create Account for GSTIN mapping
        insert new Account(
            Name = 'Test Customer',
            GSTIN__c = '29ABCDE1234F1Z5'
        );
        
        // Create Product for Invoice Items
        insert new Product__c(
            Name = 'GI U CLAMP 8" Long',
            ItemCode__c = '691'
        );
    }
    
    /*-----------------------------------------------------------
* Mock Class for All Tally Callouts
*----------------------------------------------------------*/
    private class TallyMock implements HttpCalloutMock {
        Integer counter = 1000;
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            
            String endpoint = req.getEndpoint().toLowerCase();
            
            // Authentication API
            if (endpoint.contains('auth')) {
                res.setBody('{"key":"test_key","msg":"success"}');
            }
            
            // Sales API
            else if (endpoint.contains('sales')) {
                Date yesterday = Date.today().addDays(-1);
                String formattedDate = DateTime.newInstance(
                    yesterday,
                    Time.newInstance(0, 0, 0, 0)
                ).format('yyyy-MM-dd');
                
                res.setBody(
                    '{ "tsales": [' +
                    '{' +
                    '"tvoucherno":"INV-001",' +
                    '"tvoucherdate":"' + formattedDate + '",' +
                    '"tvouchertype":"GST Invoice B2C",' +
                    '"clientid":"BEST_HMS",' +
                    '"partygstin":"29ABCDE1234F1Z5",' +
                    '"ledgerdetails":"[{\\"amount\\":\\"745.00\\"}]",' +
                    '"tvoucherid":15331,' +
                    '"invoicedetails":[' +
                    '{' +
                    '"itemname":"GI U CLAMP 8\\" Long",' +
                    '"qty":"6.00",' +
                    '"rate":"55.08",' +
                    '"taxablevalue":"330.48",' +
                    '"cgstamount":"29.74",' +
                    '"sgstamount":"29.74",' +
                    '"itemcode":691' +
                    '}' +
                    ']' +
                    '}' +
                    '] }'
                );
            }
            
            // Voucher API
            else if (endpoint.contains('voucher')) {
                Date today = Date.today();
                String formattedDate = DateTime.newInstance(
                    today,
                    Time.newInstance(0, 0, 0, 0)
                ).format('yyyy-MM-dd');
                
                res.setBody(
                    '{ "tvouchers": [' +
                    '{' +
                    '"tvoucherid":2001,' +
                    '"tvoucherdate":"' + formattedDate + '",' +
                    '"voucherdetails":[' +
                    '{' +
                    '"partygstin":"29ABCDE1234F1Z5",' +
                    '"amount":1500.50,' +
                    '"isdeemedpositive":"No"' +
                    '}' +
                    ']' +
                    '}' +
                    '] }'
                );
            }
            
            // Account Heads API
            else if (endpoint.contains('accountheads')) {
                counter++;
                String uniqueCode = String.valueOf(counter);
                
                res.setBody(
                    '{ "account_head": [' +
                    '{' +
                    '"achead":"Test Customer ' + uniqueCode + '",' +
                    '"tacgroup":"Debtors - Arun",' +
                    '"clientid":"BEST_HMS",' +
                    '"taccode":"' + uniqueCode + '",' +
                    '"gstin":"29ABCDE1234F1Z5",' +
                    '"partyaddress":"Chennai"' +
                    '}' +
                    '] }'
                );
            }
            
            return res;
        }
    }
    
    /*-----------------------------------------------------------
* Test Authentication
*----------------------------------------------------------*/
    @isTest
    static void testAuthenticate() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        String key = TallyIntegrationService.authenticate();
        Test.stopTest();
        
        assert.areEqual('test_key', key);
    }
    
    /*-----------------------------------------------------------
* Test Fetching Sales
*----------------------------------------------------------*/
    @isTest
    static void testFetchAllSales() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        List<TallySalesDTO.Invoice> sales =
            TallyIntegrationService.fetchAllSales();
        Test.stopTest();
        
        assert.areEqual(1, sales.size());
    }
    
    /*-----------------------------------------------------------
* Test Sync All Invoices
*----------------------------------------------------------*/
    @isTest
    static void testSyncAllInvoicesAsync() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        TallyIntegrationService.syncAllInvoicesAsync();
        Test.stopTest();
        
        assert.areEqual(1, [SELECT COUNT() FROM Invoice__c]);
        assert.areEqual(1, [SELECT COUNT() FROM Invoice_Items__c]);
    }
    
    /*-----------------------------------------------------------
* Test Voucher Payment Sync
*----------------------------------------------------------*/
    @isTest
    static void testSyncPaymentsFromVouchersAsync() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        TallyIntegrationService.syncPaymentsFromVouchersAsync();
        Test.stopTest();
        
        List<Payment__c> payments = [
            SELECT Id, Voucher_Id__c, Amount__c
            FROM Payment__c
        ];
        
        assert.areEqual(1, payments.size());
        assert.areEqual('2001', payments[0].Voucher_Id__c);
    }
    
    /*-----------------------------------------------------------
* Test Sync All TAC Groups (Accounts)
*----------------------------------------------------------*/
    @isTest
    static void testSyncAllTacGroupsAsync() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        TallyIntegrationService.syncAllTacGroupsAsync();
        Test.stopTest();
        
        List<Account> accounts = [
            SELECT Id, Tally_External_Id__c
            FROM Account
            WHERE Tally_External_Id__c = '1001'
        ];
        
        System.assertEquals(1, accounts.size());
    }
    
    /*-----------------------------------------------------------
* Test Direct Payment Sync Method
*----------------------------------------------------------*/
    @isTest
    static void testDirectPaymentSyncMethod() {
        Test.setMock(HttpCalloutMock.class, new TallyMock());
        
        Test.startTest();
        TallyIntegrationService.testPaymentSync();
        Test.stopTest();
        
        assert.isTrue([SELECT COUNT() FROM Payment__c] > 0);
    }
}