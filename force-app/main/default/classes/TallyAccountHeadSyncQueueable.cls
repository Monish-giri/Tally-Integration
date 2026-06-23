public class TallyAccountHeadSyncQueueable implements Queueable, Database.AllowsCallouts {

    public void execute(QueueableContext context) {
        System.debug('=== START: Tally Account Sync Queueable ===');
        TallyAccountHeadSyncService.syncAllTacGroups();
        System.debug('=== END: Tally Account Sync Queueable ===');
    }
}