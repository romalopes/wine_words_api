module Newsletter
  class TokenGenerator
    DIGEST_ALGO = "SHA256".freeze
    TOKEN_BYTES = 32

    def self.generate_raw_token
      SecureRandom.urlsafe_base64(TOKEN_BYTES)
    end

    def self.digest_token(raw_token)
      Digest::SHA256.hexdigest(raw_token)
    end

    def self.token_matches?(raw_token, digest)
      digest_token(raw_token) == digest
    end
  end
end
