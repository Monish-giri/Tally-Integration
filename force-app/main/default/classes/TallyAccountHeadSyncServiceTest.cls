@isTest
public class TallyAccountHeadSyncServiceTest {
    
    @testSetup
    static void setupData() {
        // Create org-level custom setting
        Tally_Integration_Settings__c cfg =
            new Tally_Integration_Settings__c(
                SetupOwnerId = UserInfo.getOrganizationId(),
                Client_Id__c = 'BEST_HMS',
                Username__c = 'testuser',
                Password__c = 'testpass',
                Version__c = '1.0',
                Auth_URL__c = 'https://test.com/auth',
                Account_Heads_URL__c = 'https://test.com/accountheads'
            );
        insert cfg;
    }
    
    // Mock class for HTTP callouts
    private class TallyAccountHeadMock implements HttpCalloutMock {
        
        private Integer counter = 30;
        
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            
            String endpoint = req.getEndpoint().toLowerCase();
            
            // Mock Authentication Callout
            if (endpoint.contains('auth')) {
                res.setBody('{"key":"test_key","msg":"success"}');
            }
            // Mock Account Heads Callout
            else if (endpoint.contains('accountheads')) {
                
                Integer uniqueCode = counter++;
                
                String responseBody =
                    '{' +
                    '"account_head": [' +
                    '  {' +
                    '    "achead": "Profit & Loss A/c ' + uniqueCode + '",' +
                    '    "tacgroup": "\\u0004 Primary",' +
                    '    "taccode": ' + uniqueCode + ',' +
                    '    "clientid": "BEST_HMS",' +
                    '    "gstin": "",' +
                    '    "statename": "",' +
                    '    "partyaddress": ""' +
                    '  }' +
                    ']' +
                    '}';
                
                res.setBody(responseBody);
            }
            
            return res;
        }
    }
    @isTest
    static void testSyncAllTacGroups() {
        
        // Register callout mock
        Test.setMock(HttpCalloutMock.class, new TallyAccountHeadMock());
        
        Test.startTest();
        TallyAccountHeadSyncService.syncAllTacGroups();
        Test.stopTest();
        
        List<Account> accounts = [
            SELECT Name, Tally_External_Id__c
            FROM Account
        ];
        
        assert.isTrue(accounts.size() > 0, 'No Accounts were created.');
        
        Boolean found = false;
        for (Account acc : accounts) {
            if (acc.Name.startsWith('Profit & Loss A/c')) {
                found = true;
                break;
            }
        }
        
        assert.isTrue(found,
                      'Expected account "Profit & Loss A/c" was not created.');
    }
    
    
    @isTest
    public static void testTallyAccountHeadSyncQueueable()
    {
        Test.setMock(HttpCallOutMock.class, new TallyAccountHeadMock());
        
        Test.startTest();
        system.enqueueJob(new TallyAccountHeadSyncQueueable());
        Test.stopTest();
        List<Account> accounts = [
            SELECT Name, Tally_External_Id__c
            FROM Account
        ];
        
        assert.isTrue(accounts.size() > 0, 'No Accounts were created.');
        
        Boolean found = false;
        for (Account acc : accounts) {
            if (acc.Name.startsWith('Profit & Loss A/c')) {
                found = true;
                break;
            }
        }
        
        assert.isTrue(found,
                      'Expected account "Profit & Loss A/c" was not created.');
        
    }
    
    @isTest
    public static void testTallyAccountHeadSyncSchedulable()
    {
        Test.setMock(HttpCallOutMock.class, new TallyAccountHeadMock());
        
        String cronExp = '0 0 0 1 1 ? 2099';
        
        
        Test.startTest();
        String jobId = System.schedule(
            'Test Tally Account Head Scheduler',
            cronExp,
            new TallyAccountHeadSyncSchedulable()
        );
        Test.stopTest();
        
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
            AND ApexClass.Name = 'TallyAccountHeadSyncQueueable'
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