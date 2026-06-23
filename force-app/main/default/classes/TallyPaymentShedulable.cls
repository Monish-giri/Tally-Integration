public class TallyPaymentShedulable implements Schedulable
{
	public void execute(SchedulableContext cx)
    {
        system.enqueueJob(new TallyPaymentQueueable());
    }
}