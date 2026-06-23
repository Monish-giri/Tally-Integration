# Tally Integration

Standalone Salesforce project for Besgaurd Tally sync (accounts, invoices, payments).

## Deploy

```bash
sf project deploy start --target-org YOUR_ORG --manifest manifest/package.xml --test-level RunLocalTests
```

## Retrieve

```bash
sf project retrieve start --target-org YOUR_ORG --manifest manifest/package.xml
```

## Contents

- **18 Apex classes** — `TallyIntegrationService`, sync queueables/schedulers, DTOs, tests
- **Tally_Integration_Settings__c** — org-level API config (custom setting)
- **Account** — Tally mapping fields + `GSTIN__c`
- **Invoice__c / Invoice_Items__c / Payment__c / Product__c** — fields used by sync

## Post-deploy

1. Configure **Tally Integration Settings** (org default): Auth URL, Sales URL, Voucher URL, Account Heads URL, credentials.
2. Add **Remote Site Settings** for Tally API endpoints.
3. Schedule: `TallyAccountHeadSyncSchedulable`, `TallyInvoiceScheduler`, `TallyPaymentShedulable` (optional).

## Repository

https://github.com/Monish-giri/Tally-Integration
