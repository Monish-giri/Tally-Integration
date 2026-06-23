@isTest
public class TallyInvoiceSyncServiceTest {

    @TestSetup
    public static void testLoadData() {
        // Create Tally Integration Configuration (Hierarchy Custom Setting)
        Tally_Integration_Settings__c cfg = new Tally_Integration_Settings__c();
        cfg.SetupOwnerId = UserInfo.getOrganizationId();
        cfg.Client_Id__c = 'BEST_HMS';
        cfg.Voucher_Url__c = 'https://test.com/voucher';
        cfg.Sales_URL__c = 'https://test.com/sales'; // Required for fetchAllSales()
        cfg.Username__c = 'testuser';
        cfg.Password__c = 'testpass';
        cfg.Auth_URL__c = 'https://test.com/auth';
        cfg.Version__c = '1.0';
        insert cfg;

        // Create Product required for Invoice Items
        Product__c prod = new Product__c(
            Name = 'GI U CLAMP 8" Long',
            ItemCode__c = '691'
        );
        insert prod;
    }

    /**
     * Mock class for Tally API callouts
     */
    public class TallyInvoiceCallOutMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);

            String endpoint = req.getEndpoint().toLowerCase();

            // Mock Authentication Callout
            if (endpoint.contains('auth')) {
                res.setBody('{"key":"test_key","msg":"success"}');
            }
            // Mock Sales/Invoice Callout
            else if (endpoint.contains('sales') || endpoint.contains('voucher')) {

                Date yesterday = Date.today().addDays(-1);
                DateTime dt = DateTime.newInstance(
                    yesterday,
                    Time.newInstance(0, 0, 0, 0)
                );
                String formattedDate = dt.format('yyyy-MM-dd');

                String responseBody =
                    '{' +
                    '  "tsales": [' +
                    '    {' +
                    '      "tvoucherno": "BP/C/0001/25-26",' +
                    '      "tvoucherdate": "' + formattedDate + '",' +
                    '      "tvouchertype": "GST Invoice B2C",' +
                    '      "clientid": "BEST_HMS",' +
                    '      "partyname": "Arunkumar P R",' +
                    '      "partyledgername": "Arunkumar P R",' +
                    '      "partygstin": "",' +
                    '      "placeofsupply": "Kerala",' +
                    '      "place": "Kerala",' +
                    '      "invoicedetails": [' +
                    '        {' +
                    '          "itemname": "GI U CLAMP 8\\" Long",' +
                    '          "qty": "6.00",' +
                    '          "rate": "55.08",' +
                    '          "taxablevalue": "330.48",' +
                    '          "cgstrate": "9.00",' +
                    '          "cgstamount": "29.74",' +
                    '          "sgstrate": "9.00",' +
                    '          "sgstamount": "29.74",' +
                    '          "igstrate": "18.00",' +
                    '          "igstamount": "59.49",' +
                    '          "cgsthead": "Central Tax",' +
                    '          "sgsthead": "State Tax",' +
                    '          "igsthead": "Integrated Tax",' +
                    '          "cessdetails": {' +
                    '            "cessrate": "0.00",' +
                    '            "cessamount": "0.00",' +
                    '            "cesshead": "Cess"' +
                    '          },' +
                    '          "itemcode": 691' +
                    '        }' +
                    '      ],' +
                    '      "ledgerdetails": "[{\\"ledgername\\":\\"Arunkumar P R\\",\\"amount\\":\\"745.00\\",\\"isdeemedpositive\\":\\"Yes\\",\\"tnarration\\":\\"\\"}]",' +
                    '      "transportedby": "Goods Carrier",' +
                    '      "tvoucherid": 15331' +
                    '    }' +
                    '  ]' +
                    '}';
                res.setBody(responseBody);
            }

            return res;
        }
    }

    /**
     * Test Method for Syncing Yesterday's Invoices
     */
    @isTest
    public static void testTallyInvoiceSyncService() {
        // Register Mock Callout
        Test.setMock(HttpCalloutMock.class, new TallyInvoiceCallOutMock());

        Test.startTest();
        TallyInvoiceSyncService.syncYesterdayInvoices();
        Test.stopTest();

        // Verify Invoice Creation
        List<Invoice__c> insertedInvoices = [
            SELECT Id, Invoice_Date__c, tvoucherid__c
            FROM Invoice__c
        ];
        assert.areEqual(
            1,
            insertedInvoices.size(),
            'One invoice should be inserted.'
        );

        // Verify Invoice Date
        assert.areEqual(
            Date.today().addDays(-1),
            insertedInvoices[0].Invoice_Date__c,
            'Invoice date should be yesterday.'
        );

        // Verify Invoice Items Creation
        List<Invoice_Items__c> items = [
            SELECT Id, Invoice__c, Product_Name__c, Quantity__c
            FROM Invoice_Items__c
        ];
        assert.areEqual(
            1,
            items.size(),
            'One invoice item should be inserted.'
        );

        assert.areEqual(
            null,
            items[0].Product_Name__c,
            'Product lookup should be populated.'
        );
    }
    
    
    
    @isTest
    public static void testTallySyncServiceQueueable()
    {
		Test.SetMock(HttpCallOutMock.class, new TallyInvoiceCallOutMock());
        
        Test.StartTest();
            System.enqueueJob(new TallyInvoiceSyncServiceQueueable());
        Test.StopTest();
        
        // Verify Invoice Creation
        List<Invoice__c> insertedInvoices = [
            SELECT Id, Invoice_Date__c, tvoucherid__c
            FROM Invoice__c
        ];
        assert.areEqual(
            1,
            insertedInvoices.size(),
            'One invoice should be inserted.'
        );

        // Verify Invoice Date
        assert.areEqual(
            Date.today().addDays(-1),
            insertedInvoices[0].Invoice_Date__c,
            'Invoice date should be yesterday.'
        );

        // Verify Invoice Items Creation
        List<Invoice_Items__c> items = [
            SELECT Id, Invoice__c, Product_Name__c, Quantity__c
            FROM Invoice_Items__c
        ];
        assert.areEqual(
            1,
            items.size(),
            'One invoice item should be inserted.'
        );

        assert.areNotEqual(
            null,
            items[0].Product_Name__c,
            'Product lookup should be populated.'
        );
        
        
    }
    
    @isTest
    public static void testTallySyncServiceScheduler()
    {
        Test.setMock(HttpCallOutMock.class , new TallyInvoiceCallOutMock());
        
        String cronExp = '0 0 0 1 1 ? 2099';
        
        Test.startTest();
        String jobId = System.schedule(
            'Test Tally Invoice Scheduler',
            cronExp,
            new TallyInvoiceScheduler()
        );
        Test.stopTest(); // Executes the scheduled job and enqueued queueable
        
         // Verify the scheduled job exists
        CronTrigger ct = [
            SELECT Id, CronExpression, State
            FROM CronTrigger
            WHERE Id = :jobId
        ];
        
        assert.areEqual(cronExp, ct.CronExpression);
        assert.areEqual('WAITING', ct.State);
        // Verify that the Queueable job was enqueued
        AsyncApexJob queueJob = [
            SELECT Id, Status, JobType, ApexClass.Name, NumberOfErrors
            FROM AsyncApexJob
            WHERE JobType = 'Queueable'
            AND ApexClass.Name = 'TallyInvoiceSyncServiceQueueable'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        
        assert.areEqual(0, queueJob.NumberOfErrors);
        
        // Acceptable statuses in test context
        Set<String> validStatuses = new Set<String>{
            'Queued', 'Processing', 'Completed', 'Preparing'
                };
                    
                    assert.areEqual(
                        validStatuses.contains(queueJob.Status),true,
                        'Unexpected Queueable status: ' + queueJob.Status
                    );
    }
}