module Newsletter
  class ProviderNotConfiguredError < StandardError; end

  class << self
    attr_writer :provider

    def provider
      @provider ||= if Rails.env.test?
                      Newsletter::FakeProvider.new
                    else
                      provider_name = AppSetting.newsletter_provider&.downcase
                      case provider_name
                      when "brevo"
                        Newsletter::BrevoProvider.new
                      when nil, ""
                        Rails.logger.warn("[Newsletter] No provider configured, using FakeProvider")
                        Newsletter::FakeProvider.new
                      else
                        raise ProviderNotConfiguredError, "Unknown newsletter provider: #{provider_name}"
                      end
                    end
    end

    def configure(&block)
      block.call(self) if block_given?
    end
  end

  # Provider contract interface
  class Provider
    # Sync a subscription with the provider
    # @param subscription [NewsletterSubscription]
    # @return [void]
    def sync_subscription(subscription)
      raise NotImplementedError
    end

    # Suppress a contact (unsubscribe/bounce/complaint)
    # @param email [String]
    # @return [void]
    def suppress_contact(email)
      raise NotImplementedError
    end

    # Process a webhook event from the provider
    # @param payload [Hash]
    # @param signature [String]
    # @return [Hash] normalized event data
    def process_webhook(payload, signature)
      raise NotImplementedError
    end

    # Provider capabilities
    # @return [Hash]
    def capabilities
      {
        supports_webhooks: false,
        supports_suppression_list: false,
        supports_tags: false
      }
    end
  end
end