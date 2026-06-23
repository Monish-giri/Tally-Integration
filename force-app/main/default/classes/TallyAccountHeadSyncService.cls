public with sharing class TallyAccountHeadSyncService {

    // Sync all TAC Groups
    public static void syncAllTacGroups() {

        if (TallyIntegrationService.TAC_GROUPS.isEmpty()) {
            return;
        }

        String key = TallyIntegrationService.authenticate();
        List<Account> allAccountsToUpsert = new List<Account>();

        for (String tacgroup : TallyIntegrationService.TAC_GROUPS) {
            List<TallyAccountHeadsDTO.AccountHeadItem> items =
                TallyIntegrationService.fetchAccountHeads(key, tacgroup);

            allAccountsToUpsert.addAll(
                TallyIntegrationService.buildAccountsFromItems(items)
            );
        }

        if (!allAccountsToUpsert.isEmpty()) {
            upsert allAccountsToUpsert Tally_External_Id__c;
        }
    }
}