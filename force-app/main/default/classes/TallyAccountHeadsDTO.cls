public class TallyAccountHeadsDTO {

    public class AccountHeadRequest {
        public String key;
        public String clientid;
        public String tacgroup;
    }

    public class AccountHeadItem {
        public String achead;
        public String tacgroup;
        public Integer taccode;
        public Integer tfirmid;
        public String clientid;
        public String gstin;
        public String statename;
        public String partyaddress;
    }

    public class AccountHeadResponse {
        public List<AccountHeadItem> account_head;
        public Integer e;
        public String msg;
    }

}