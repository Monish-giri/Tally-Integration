public class TallyPaymentQueueable implements Queueable, Database.AllowsCallouts
{
    public void execute(QueueableContext cx)
    {
            TallyPaymentService.syncPayments();
    }
}