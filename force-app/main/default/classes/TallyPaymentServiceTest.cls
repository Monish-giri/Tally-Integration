@isTest
public class TallyPaymentServiceTest 
{
    @testSetup
    public static void testLoadData() {
        // Create Account
        Account acc = new Account(
            Name = 'Rajadhani Steels',
            GSTIN__c = '32ABFFR3940J1Z7'
        );
        insert acc;
        
        // Create Tally Integration Configuration
        Tally_Integration_Settings__c cfg = new Tally_Integration_Settings__c();
        cfg.SetupOwnerId = UserInfo.getOrganizationId(); // Required for hierarchy custom settings
        cfg.Client_Id__c = 'BEST_HMS';
        cfg.Voucher_Url__c = 'https://test.com/voucher';
        cfg.Username__c = 'testuser';
        cfg.Password__c = 'testpass';
        cfg.Auth_URL__c = 'https://test.com/auth';
        cfg.Version__c = '1.0';
        insert cfg;
    }
    
    //Mock Test For HttpCallOut
    
    public class TallyPaymentMock implements HttpCalloutMock {
        
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            
            String endpoint = req.getEndpoint().toLowerCase();
            
            // Mock Authentication Callout
            if (endpoint.contains('auth')) {
                res.setBody(
                    '{' +
                    '"key": "test_key",' +
                    '"msg": "success"' +
                    '}'
                );
            }
            // Mock Voucher Callout
            else if (endpoint.contains('voucher')) {
                res.setBody(
                    '{' +
                    '"tvouchers": [' +
                    '  {' +
                    '    "tvoucherno": 1,' +
                    '    "tvouchertype": "Receipt",' +
                    '    "tvoucherdate": "2025-04-02",' +
                    '    "clientid": "BEST_HMS",' +
                    '    "tnarration": "PAYMENT RECEIVED FROM COUSTOMER",' +
                    '    "place": "",' +
                    '    "vehicle": "",' +
                    '    "voucherdetails": [' +
                    '      {' +
                    '        "ledgername": "Rajadhani Steels",' +
                    '        "amount": "56876.00",' +
                    '        "isdeemedpositive": "No",' +
                    '        "partygstin": "32ABFFR3940J1Z7",' +
                    '        "statename": ""' +
                    '      },' +
                    '      {' +
                    '        "ledgername": "HDFC CURRENT ACCOUNT",' +
                    '        "amount": "56876.00",' +
                    '        "isdeemedpositive": "Yes",' +
                    '        "partygstin": "",' +
                    '        "statename": ""' +
                    '      }' +
                    '    ]' +
                    '  }' +
                    ']' +
                    '}'
                );
            }
            // Default fallback (for debugging)
            else {
                res.setBody('{"key":"test_key","msg":"success"}');
            }
            
            return res;
        }
    }
    
    @isTest
    public static void TestTallyPaymentService()
    {
        Test.setMock(HttpCalloutMock.class, new TallyPaymentMock());
        
        Test.startTest();
        TallyPaymentService.syncPayments();
        Test.stopTest();
        
        List<Payment__c> insertedPayments = [
            SELECT Id,Amount__c 
            FROM Payment__c
        ];
        assert.areEqual(1,insertedPayments.size(),'Response Not Came Properly');
        system.debug(insertedPayments.size());
    }
    
    @isTest
    static void testTallyPaymentServiceQueueable()
    {
        // Set the mock for both authentication and voucher callouts
        Test.setMock(HttpCalloutMock.class, new TallyPaymentMock());
        
        Test.startTest();
        // Enqueue the Queueable Job
        System.enqueueJob(new TallyPaymentQueueable());
        Test.stopTest(); // Ensures asynchronous execution completes
        
        // Verify that payments were inserted
        List<Payment__c> insertedPayments = [
            SELECT Id, Amount__c, Voucher_Id__c, Account__c
            FROM Payment__c
        ];
        
        assert.areEqual(
            1,
            insertedPayments.size(),
            'Queueable should insert exactly one payment record.'
        );
        
        assert.areNotEqual(
            null,
            insertedPayments[0].Account__c,
            'Payment should be linked to the correct Account.'
        );
    }
    
    @isTest
    static void testTallyPaymentServiceSchedulable() {
        
        // Register mock for authentication and voucher callouts
        Test.setMock(HttpCalloutMock.class, new TallyPaymentMock());
        
        String cronExp = '0 0 0 1 1 ? 2099';
        
        Test.startTest();
        String jobId = System.schedule(
            'Test Tally Payment Scheduler',
            cronExp,
            new TallyPaymentShedulable()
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
            AND ApexClass.Name = 'TallyPaymentQueueable'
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