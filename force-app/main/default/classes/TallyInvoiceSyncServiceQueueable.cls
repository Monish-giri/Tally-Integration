public class TallyInvoiceSyncServiceQueueable implements System.Queueable, Database.AllowsCallouts
{
    public void execute(QueueableContext context) 
    {
        TallyInvoiceSyncService.syncYesterdayInvoices();
    }
}