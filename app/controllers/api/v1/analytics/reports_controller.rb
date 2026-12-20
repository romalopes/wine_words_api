module Api
  module V1
    module Analytics
      # Reporting endpoints (Phase 7).
      #
      # All endpoints require authenticated user with Reviewer, Editor, or Admin role.
      # Returns 401 for unauthenticated, 403 for insufficient role, 404 for
      # out-of-scope content (never 403 to avoid existence disclosure).
      #
      # Common query params:
      #   period: 7d | 30d | 90d | 1y | all (default: 30d)
      #   start_date / end_date: YYYY-MM-DD (Sydney dates, narrow period)
      #   sort: views | unique_viewers | likes | comments | engagement_rate | published_at
      #   direction: asc | desc
      #   page / per_page: pagination
      #   grouping: day | week | none (for timeseries/content_detail)
      #   include_zero_views: boolean (for top_content)
      class ReportsController < ApplicationController
        before_action :authenticate_user!
        before_action :enforce_email_verification!
        before_action :require_reporting_access!

        # Short-lived caching for the dashboard reports. The dashboard fires
        # summary + top_content + timeseries together on every filter change;
        # each report re-runs several aggregate scans, and pagination/sort
        # switches replay the same summary/timeseries work. A 60-second cache
        # means identical requests (same user/scope, same resolved period
        # window, same endpoint-relevant params) reuse the last result. Keys
        # include the user id — the scope is role-derived — so cached results
        # never leak between users or roles.
        REPORT_CACHE_TTL = 60.seconds

        # GET /api/v1/analytics/summary
        def summary
          period, period_error = resolve_period
          return render_period_error(period_error) if period_error

          result = cached_report("summary", period) do
            ::Analytics::Summary.call(@scope, period, reporting_params)
          end

          render json: result
        end

        # GET /api/v1/analytics/top_content
        def top_content
          period, period_error = resolve_period
          return render_period_error(period_error) if period_error

          result = cached_report("top_content", period, top_content_cache_key_parts) do
            ::Analytics::TopContent.call(@scope, period, reporting_params)
          end

          render json: result
        end

        # GET /api/v1/analytics/content/:content_type/:id
        def content_detail
          period, period_error = resolve_period
          return render_period_error(period_error) if period_error

          content_type = params[:content_type].to_s.classify
          content_id = params[:id].to_i

          unless %w[Article Review Wine].include?(content_type)
            return render json: { error: "Invalid content_type" }, status: :unprocessable_entity
          end

          result = ::Analytics::ContentDetail.call(@scope, period, content_type, content_id, reporting_params)

          if result.nil?
            return render json: { error: "Not found" }, status: :not_found
          end

          render json: result
        end

        # GET /api/v1/analytics/timeseries
        def timeseries
          period, period_error = resolve_period
          return render_period_error(period_error) if period_error

          result = cached_report("timeseries", period, [ reporting_params[:grouping].to_s ]) do
            ::Analytics::Timeseries.call(@scope, period, reporting_params)
          end

          render json: result
        end

        # GET /api/v1/analytics/wine-insights
        def wine_insights
          period, period_error = resolve_period
          return render_period_error(period_error) if period_error

          result = ::Analytics::WineInsights.call(@scope, period, reporting_params)

          render json: result
        end

        private

        def require_reporting_access!
          @scope = ::Analytics::Scope.new(current_user)
          authorize :analytics, :report?, policy_class: AnalyticsPolicy
        end

        # Cache key: endpoint, user (scope is role-derived), the resolved
        # period window (start/end), plus whatever endpoint-specific params
        # change the result. Everything else on the request is irrelevant and
        # must not fragment the key.
        def cached_report(kind, period, extra = [])
          key = [
            "analytics/v1/#{kind}",
            current_user.id,
            @scope.scope_label,
            period.token,
            period.start_at&.utc&.iso8601,
            period.end_at&.utc&.iso8601,
            *extra
          ]
          Rails.cache.fetch(key, expires_in: REPORT_CACHE_TTL) { yield }
        end

        # Params Analytics::TopContent actually reads. content_type/grouping
        # are ignored by that service. include_zero_views is cast the same way
        # the service casts it so "false" and "true" never share an entry.
        def top_content_cache_key_parts
          p = reporting_params
          [
            p[:sort].to_s,
            p[:direction].to_s,
            p[:page].to_i,
            p[:per_page].to_i,
            ActiveModel::Type::Boolean.new.cast(p[:include_zero_views]) ? true : false
          ]
        end

        def resolve_period
          ::Analytics::Period.resolve(
            params,
            max_range_days: Rails.application.config.analytics[:max_custom_range_days],
            history_from: earliest_accepted_event_at
          )
        end

        # MIN(viewed_at) over accepted events is a scan repeated on every
        # analytics request (three times per dashboard load). The earliest
        # event only ever moves earlier when old events are backfilled, so a
        # 5-minute cache is safe (skip_nil avoids caching "no events yet").
        def earliest_accepted_event_at
          Rails.cache.fetch("analytics/v1/earliest_accepted_viewed_at", expires_in: 5.minutes, skip_nil: true) do
            ::Analytics::Event.accepted.minimum(:viewed_at)
          end
        end

        def render_period_error(error)
          message = case error
          when ::Analytics::Period::INVALID_PERIOD
            "period must be one of: #{::Analytics::Period::PERIOD_TOKENS.join(', ')}"
          when ::Analytics::Period::INVALID_DATE_RANGE
            "start_date/end_date must be valid YYYY-MM-DD dates, end_date >= start_date, and within the period window"
          when ::Analytics::Period::RANGE_TOO_LONG
            "custom date range exceeds maximum of #{Rails.application.config.analytics[:max_custom_range_days]} days"
          else
            "Invalid period"
          end
          render json: { error: message }, status: :unprocessable_entity
        end

        def reporting_params
          # Extract and whitelist params for downstream services
          params.permit(
            :sort, :direction, :page, :per_page,
            :grouping, :include_zero_views,
            :start_date, :end_date, :period
          ).to_h.symbolize_keys
        end
      end
    end
  end
end
