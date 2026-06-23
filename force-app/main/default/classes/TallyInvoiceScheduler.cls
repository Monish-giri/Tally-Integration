global class TallyInvoiceScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {
        System.enqueueJob(new TallyInvoiceSyncServiceQueueable());
    }
}