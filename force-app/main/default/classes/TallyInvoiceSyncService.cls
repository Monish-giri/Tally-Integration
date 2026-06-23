public with sharing class TallyInvoiceSyncService {

    public static void syncYesterdayInvoices() {

        Date yesterday = Date.today().addDays(-1);
        System.debug('Syncing invoices for date: ' + yesterday);

        List<TallySalesDTO.Invoice> allSales =
            TallyIntegrationService.fetchAllSales();

        if (allSales.isEmpty()) {
            System.debug('No invoices received from Tally.');
            return;
        }

        // Filter only yesterday's invoices
        List<TallySalesDTO.Invoice> yesterdaySales =
            new List<TallySalesDTO.Invoice>();

        for (TallySalesDTO.Invoice inv : allSales) {
            if (inv != null && !String.isBlank(inv.tvoucherdate)) {
                try {
                    Date invoiceDate = Date.valueOf(inv.tvoucherdate);
                    if (invoiceDate == yesterday) {
                        yesterdaySales.add(inv);
                    }
                } catch (Exception e) {
                    System.debug('Invalid date format: ' + inv.tvoucherdate);
                }
            }
        }

        System.debug('Invoices from yesterday: ' + yesterdaySales.size());

        if (yesterdaySales.isEmpty()) {
            return;
        }

        // Build and upsert invoices
        List<Invoice__c> invoicesToUpsert =
            TallyIntegrationService.buildInvoices(yesterdaySales);

        if (!invoicesToUpsert.isEmpty()) {
            upsert invoicesToUpsert tvoucherid__c;
        }

        // Collect voucher IDs
        Set<String> tvoucherIds = new Set<String>();
        for (TallySalesDTO.Invoice inv : yesterdaySales) {
            if (inv != null && inv.tvoucherid != null) {
                tvoucherIds.add(String.valueOf(inv.tvoucherid));
            }
        }

        if (tvoucherIds.isEmpty()) {
            return;
        }

        // Fetch stored invoices
        List<Invoice__c> storedInvoices = [
            SELECT Id, tvoucherid__c
            FROM Invoice__c
            WHERE tvoucherid__c IN :tvoucherIds
        ];

        if (storedInvoices.isEmpty()) {
            return;
        }

        // Build and insert invoice items
        List<Invoice_Items__c> itemsToInsert =
            TallyIntegrationService.buildInvoiceItems(
                storedInvoices,
                yesterdaySales
            );

        if (!itemsToInsert.isEmpty()) {
            insert itemsToInsert;
        }
    }
}