public class TallyVoucherDTO {

    public class VoucherResponse {
        public List<Voucher> tvouchers;
    }

    public class Voucher {
        public Integer tvoucherno;
        public String tvouchertype;
        public String tvoucherdate;
        public String tnarration;
        public Integer tvoucherid;
        public List<VoucherDetail> voucherdetails;
    }

    public class VoucherDetail {
        public String ledgername;
        public Decimal amount;
        public String isdeemedpositive;
        public String partygstin;
        public String statename;
    }
}