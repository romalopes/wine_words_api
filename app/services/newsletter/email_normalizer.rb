module Newsletter
  class EmailNormalizer
    def self.normalize(email)
      email.to_s.strip.downcase
    end
  end
end
