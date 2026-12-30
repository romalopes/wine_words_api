# Sends a confirmation email to the person who submitted the contact form.
#
# One job per submission keeps retries safe: a bounced/failed address is retried
# on its own without affecting staff notifications.
#
# The message row already exists when this runs (the public endpoint commits
# before enqueuing), so a delivery failure can never lose the submission.
module ContactMessages
  class ConfirmationJob < ApplicationJob
    queue_as :default

    # Transient provider/network failures are retried with backoff; the message
    # remains persisted and visible in the inbox regardless of the outcome.
    retry_on StandardError, wait: :polynomially_longer, attempts: 4

    # The message was deleted (or the job outlived the retention window): the
    # work is no longer meaningful.
    discard_on ActiveRecord::RecordNotFound

    def perform(contact_message_id)
      message = ContactMessage.find(contact_message_id)

      ContactMessagesMailer.confirmation(message.id).deliver_now

      Rails.logger.info(
        "[ContactMessages::ConfirmationJob] message #{message.id} confirmation sent to submitter"
      )
    end
  end
end
