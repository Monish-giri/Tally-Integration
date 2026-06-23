public class TallyAuthDTO {

    public class AuthRequest {
        public String client_id;
        public String username;
        public String password;
        public String ver;
    }

    public class AuthResponse {
        public String key;
        public Integer e;
        public String msg;
    }

}