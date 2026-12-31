# frozen_string_literal: true

# Parses API_SESSION_TTL_DAYS into the SECONDS value warden-jwt_auth expects.
#
# Lives in lib/ and is required explicitly by the Devise initializer: that
# initializer runs BEFORE Zeitwerk autoloading is set up during boot, so app/
# constants are not reachable there (see config/application.rb for the same
# pattern with the mail transports).
#
# Two traps this guards against, both of which produce exactly the same
# production symptom — every authenticated request answering
# 401 {"error":"Signature has expired"} (JWT::ExpiredSignature):
#
#   1. Units. `jwt.expiration_time` is in SECONDS (TokenEncoder builds the
#      claim as `exp = iat + expiration_time`; the gem's own default is 3600),
#      while this variable is named and documented in DAYS. Feeding the raw
#      day count minted 7-SECOND tokens (2026-12-31 incident), so the value is
#      converted explicitly.
#
#   2. Blank / non-numeric values. `"".to_i` is 0, which would mean
#      exp == iat — a token that is expired the moment it is issued. Those
#      fall back to the default instead, with a boot warning, and a value over
#      a year warns because the usual cause is pasting a seconds value
#      (e.g. 604800) into a DAYS variable.
class SessionTtl
  DEFAULT_DAYS = 7
  MAX_SANE_DAYS = 365

  class << self
    # The token lifetime in seconds, for `Devise::JWT` / `Warden::JWTAuth`
    # `expiration_time`. Reads ENV by default; pass a raw string to test.
    def expiration_time(raw = ENV["API_SESSION_TTL_DAYS"])
      days(raw).days.to_i
    end

    # The configured number of days. Anything unparseable becomes the default.
    def days(raw)
      value = raw.to_s.strip

      unless value.match?(/\A\d+\z/)
        warn!(
          "API_SESSION_TTL_DAYS=#{value.inspect} is not a day count; " \
          "using the #{DEFAULT_DAYS}-day default (the variable is in DAYS)"
        ) if value.present?
        return DEFAULT_DAYS
      end

      days = value.to_i
      if days > MAX_SANE_DAYS
        warn!(
          "API_SESSION_TTL_DAYS=#{days} is over #{MAX_SANE_DAYS} days. " \
          "If you meant seconds (604800 for 7 days), divide by 86 400 — " \
          "the variable is in DAYS."
        )
      end
      days
    end

    private

    def warn!(message)
      Rails.logger.warn("[devise] #{message}")
    end
  end
end
