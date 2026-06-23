global class TallyAccountHeadSyncSchedulable implements Schedulable {

    global void execute(SchedulableContext sc) {
        System.enqueueJob(new TallyAccountHeadSyncQueueable());
    }
}