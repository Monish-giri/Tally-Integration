public class TallySalesDTO {

    public class CessDetails {
        public String cessrate;
        public String cessamount;
        public String cesshead;
    }

    public class InvoiceItem {
        public String itemname;
        public String qty;            // comes as string; convert to Decimal in service
        public String rate;
        public String taxablevalue;
        public String cgstrate;
        public String cgstamount;
        public String igstrate;
        public String igstamount;
        public String cgsthead;
        public String sgsthead;
        public String igsthead;
        public CessDetails cessdetails;
        public Integer itemcode;
        public String sgstamount;     // expected in API; if missing, treat as 0
    }

    public class LedgerDetail {
        public String ledgername;
        public String amount;
        public String isdeemedpositive;
        public String tnarration;
    }

    public class Invoice {
        public String tvoucherno;
        public String tvoucherdate;     // yyyy-MM-dd
        public String tvouchertype;
        public String clientid;
        public String partyname;
        public String partyledgername;
        public String partygstin;
        public String placeofsupply;
        public String place;
        public List<InvoiceItem> invoicedetails;
        // In API this is a JSON string, not a real array
        public String ledgerdetails;
        public String transportedby;
        public Integer tvoucherid;
    }

    // Wrapper for {"tsales": [ ... ]}
    public class SalesResponse {
        public List<Invoice> tsales;
    }
}