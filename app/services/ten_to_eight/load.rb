module TenToEight
  # Port of import/load_to_ea.py, writing straight to the models. Matches existing
  # records (categories/services by name, providers by email or name, customers by
  # email or name+phone) so re-runs do not duplicate. Pronoun lands in custom_field_1, access
  # needs in custom_field_2, and consent not granted in do_not_contact (GDPR).
  class Load
    PHASES = %w[categories services providers assistants admins customers appointment_statuses appointments
                appointment_series working_plan_exceptions notifications webhooks consents settings].freeze

    def initialize(data, phases:, create_providers: false, progress: nil, images_dir: nil)
      @data = data
      @phases = Array(phases) & PHASES
      @create_providers = create_providers
      @progress = progress
      @images_dir = images_dir
      @counts = {}
      @errors = []
    end

    def call
      Activity.silenced { load_all }
    end

    private

    def load_all
      load_categories if phase?("categories")
      load_services if phase?("services")
      load_providers if phase?("providers")
      load_assistants if phase?("assistants")
      load_admins if phase?("admins")
      load_customers if phase?("customers")
      load_appointment_statuses if phase?("appointment_statuses")
      load_appointments if phase?("appointments")
      load_appointment_series if phase?("appointment_series")
      load_working_plan_exceptions if phase?("working_plan_exceptions")
      load_notifications if phase?("notifications")
      load_webhooks if phase?("webhooks")
      load_consents if phase?("consents")
      load_settings if phase?("settings")
      { counts: @counts, errors: @errors }
    end

    def phase?(name) = @phases.include?(name)

    # Restores every exported setting by internal key; new settings flow through
    # automatically because the export dumps the whole settings table.
    def load_settings
      counts = track("settings")
      Array(@data[:settings]).each do |row|
        guard("settings", counts, row[:name]) do
          next counts[:skipped] += 1 if row[:name].blank?

          existing = Setting.find_by(name: row[:name])
          Setting.set(row[:name], row[:value].to_s)
          counts[existing ? :matched : :created] += 1
        end
      end
    end

    def track(phase)
      @counts[phase.to_sym] = { created: 0, matched: 0, skipped: 0, failed: 0 }
      @progress&.call(phase)
      @counts[phase.to_sym]
    end

    # A bad record must not abort the run: count it, remember what failed and
    # carry on. Returns the block value, or nil on failure.
    def guard(phase, counts, item)
      yield
    rescue ActiveRecord::ActiveRecordError => e
      counts[:failed] += 1
      @errors << { phase: phase, item: item, message: e.message }
      nil
    end

    # Attach a picture referenced by filename from the import bundle's images
    # directory. A complete existing picture is kept; one missing a resized
    # copy (an interrupted import) is attached again.
    def attach_picture(record, filename)
      return if @images_dir.blank? || filename.blank? || PictureVariants.complete?(record)

      path = File.join(@images_dir, File.basename(filename.to_s))
      return unless File.exist?(path)

      PictureVariants.attach(record, path, filename: File.basename(path),
                                           content_type: Marcel::MimeType.for(Pathname.new(path)))
    end

    def load_categories
      counts = track("categories")
      extras = Array(@data[:categories])
      extra_by_name = extras.index_by { |row| row[:name] }
      names = (@data[:services].map { |service| service[:category] } +
               extras.map { |row| row[:name] }).compact.uniq
      @category_ids = {}
      names.each do |name|
        extra = extra_by_name[name] || {}
        category = ServiceCategory.find_by(name: name)
        if category
          counts[:matched] += 1
          if category.description.blank? && extra[:description].present?
            category.update(description: extra[:description])
          end
          category.update(is_hidden: extra[:is_hidden]) if extra.key?(:is_hidden) &&
                                                           category.is_hidden != extra[:is_hidden]
          category.update(sort_order: extra[:sort_order]) if extra[:sort_order] &&
                                                             category.sort_order != extra[:sort_order]
        else
          category = guard("categories", counts, name) do
            ServiceCategory.create!(name: name, description: extra[:description],
                                    is_hidden: extra[:is_hidden] || false, sort_order: extra[:sort_order])
          end
          next unless category

          counts[:created] += 1
        end
        attach_picture(category, extra[:picture])
        @category_ids[name] = category.id
      end
    end

    def load_services
      counts = track("services")
      @category_ids ||= ServiceCategory.pluck(:name, :id).to_h
      @data[:services].each do |row|
        service = find_service(row[:name])
        if service
          counts[:matched] += 1
          if service.description.blank? && row[:description].present?
            service.update(description: row[:description])
          end
          service.update(sort_order: row[:sort_order]) if row[:sort_order] && service.sort_order != row[:sort_order]
        else
          service = guard("services", counts, row[:name]) do
            Service.create!(
              name: row[:name], duration: [ (row[:duration] || 30).to_i, 5 ].max,
              price: row[:price] || 0, currency: row[:currency].presence || "GBP",
              description: row[:description], color: row[:color],
              attendants_number: row[:attendants_number] || 1, is_private: row[:is_private] || false,
              sort_order: row[:sort_order], id_service_categories: @category_ids[row[:category]]
            )
          end
          next unless service

          catalogue << service
          counts[:created] += 1
        end
        attach_picture(service, row[:picture])
        service_ids[row[:name]] = service.id
      end
    end

    # Configured services, held once per run so matching does not query per name.
    def catalogue
      @catalogue ||= Service.all.to_a
    end

    def find_service(name)
      ServiceMatch.find(name, catalogue)
    end

    # Service name => id, resolved through find_service on first use so the
    # providers, series and appointments phases link drifted 10to8 names to the
    # configured service even when the services phase did not run.
    def service_ids
      @service_ids ||= Hash.new { |ids, name| ids[name] = find_service(name)&.id }
    end

    def load_providers
      counts = track("providers")
      role = Role.find_by!(slug: Role::PROVIDER)
      @provider_ids = {}
      providers = User.providers.to_a

      @data[:staff].each do |row|
        provider = match_provider(providers, row)
        if provider
          counts[:matched] += 1
          updates = {}
          updates[:about] = row[:about] if provider.about.blank? && row[:about].present?
          if provider.services_description.blank? && row[:services_description].present?
            updates[:services_description] = row[:services_description]
          end
          updates[:sort_order] = row[:sort_order] if row[:sort_order] && provider.sort_order != row[:sort_order]
          updates[:is_private] = row[:is_private] if !row[:is_private].nil? && provider.is_private != row[:is_private]
          provider.update(updates) if updates.any?
          restore_password(provider, row[:password_hash])
          restore_sync_settings(provider, row[:sync])
        elsif @create_providers && row[:email].present?
          provider = guard("providers", counts, row[:name].presence || row[:email]) do
            user = User.create!(
              name: row[:name], email: row[:email], phone_number: row[:phone],
              about: row[:about], services_description: row[:services_description],
              sort_order: row[:sort_order], is_private: row[:is_private] || false,
              timezone: "Europe/London", role: role
            )
            user.create_settings!(
              username: row[:username].presence || row[:email].split("@").first,
              password: row[:password_hash].presence || Passwords.hash(SecureRandom.base58(12)),
              notifications: false,
              working_plan: row[:working_plan].to_json,
              **(row[:sync] || {})
            )
            user
          end
          next unless provider

          counts[:created] += 1
        else
          counts[:skipped] += 1
          next
        end

        guard("providers", counts, row[:name].presence || row[:email]) do
          row[:services].filter_map { |name| service_ids[name] }.each do |service_id|
            ServiceProviderLink.find_or_create_by!(id_users: provider.id, id_services: service_id)
          end
        end
        attach_picture(provider, row[:picture])
        @provider_ids[row[:name]] = provider.id
      end
    end

    # An existing provider for a staff row: same email, else same name, else the
    # row's first name when exactly one provider is called that (10to8 exports
    # "Adae Bajomo", the app may hold "Adae"). Case-insensitive throughout.
    def match_provider(providers, row)
      email = row[:email].to_s.downcase
      name = row[:name].to_s.strip.downcase
      first_name = name.split(" ").first

      (email.present? && providers.find { |p| p.email.to_s.downcase == email }) ||
        providers.find { |p| p.name.to_s.strip.downcase == name } ||
        begin
          candidates = providers.select { |p| p.name.to_s.strip.downcase == first_name }
          candidates.one? ? candidates.first : nil
        end
    end

    # Staff name => provider id for an appointments run without the providers phase.
    def match_existing_providers
      providers = User.providers.to_a
      @data[:staff].each_with_object({}) do |row, map|
        provider = match_provider(providers, row)
        map[row[:name]] = provider.id if provider
      end
    end

    # Hashes round-trip as stored, so restored logins keep their passwords.
    def restore_password(user, password_hash)
      user.settings.update(password: password_hash) if password_hash.present? && user.settings
    end

    # Notification flag and calendar sync credentials from an ODS export.
    def restore_sync_settings(user, sync)
      user.settings.update(sync) if sync.present? && user.settings
    end

    # Series are recreated and relinked to the restored appointments that fall on
    # their dates; missing future dates are booked again.
    def load_appointment_series
      counts = track("appointment_series")
      provider_ids = @provider_ids || match_existing_providers
      customer_ids = @customer_ids || match_existing_customers

      Array(@data[:appointment_series]).each do |row|
        provider_id = provider_ids[row[:staff]]
        service_id = service_ids[row[:service]]
        customer_id = customer_ids[row[:customer_ext_id]]
        next counts[:skipped] += 1 if provider_id.nil? || service_id.nil? || customer_id.nil?

        guard("appointment_series", counts, "#{row[:staff]} / #{row[:customer_ext_id]} from #{row[:starts_on]}") do
          attrs = { id_users_provider: provider_id, id_users_customer: customer_id, id_services: service_id,
                    starts_on: row[:starts_on], start_time: row[:start_time] }
          series = AppointmentSeries.find_by(attrs)
          if series
            counts[:matched] += 1
            next
          end

          series = AppointmentSeries.create!(
            attrs.merge(schedule: row[:schedule], ends_on: row[:ends_on], duration: row[:duration],
                        notes: row[:notes], location: row[:location], status: row[:status], color: row[:color],
                        skipped: row[:skipped], removed: row[:removed])
          )
          link_series_appointments(series)
          series.materialise
          counts[:created] += 1
        end
      end
    end

    def link_series_appointments(series)
      dates = series.dates_between(series.starts_on, series.horizon)
      Appointment.where(id_users_provider: series.id_users_provider, id_users_customer: series.id_users_customer,
                        id_services: series.id_services, series_id: nil).find_each do |appointment|
        date = appointment.start_datetime.to_date
        next unless dates.include?(date) && appointment.start_datetime.strftime("%H:%M") == series.start_time

        appointment.update!(series_id: series.id, occurrence_at: date)
      end
    end

    # Replaces each listed provider's exceptions with the exported set.
    def load_working_plan_exceptions
      counts = track("working_plan_exceptions")
      providers = User.providers.to_a
      by_provider = Array(@data[:working_plan_exceptions]).group_by { |row| row[:provider] }

      by_provider.each do |provider_name, rows|
        provider = match_provider(providers, { name: provider_name })
        next counts[:skipped] += rows.size unless provider

        guard("working_plan_exceptions", counts, provider_name) do
          WorkingPlanException.transaction do
            provider.working_plan_exceptions.delete_all
            rows.each do |row|
              WorkingPlanException.create!(
                provider: provider, start_date: row[:start_date], end_date: row[:end_date],
                start_time: row[:start_time], end_time: row[:end_time], breaks: row[:breaks]
              )
            end
          end
          counts[:created] += rows.size
        end
      end
    end

    # Templates match on title and event.
    # Special kinds match on kind (so a renamed special is restored), customs on name.
    def load_appointment_statuses
      counts = track("appointment_statuses")
      Array(@data[:appointment_statuses]).each do |row|
        guard("appointment_statuses", counts, row[:name]) do
          status = row[:kind] == "custom" ? nil : AppointmentStatus.of(row[:kind])
          status ||= AppointmentStatus.find_or_initialize_by(name: row[:name])
          created = status.new_record?
          status.update!(row)
          counts[created ? :created : :matched] += 1
        end
      end
    end

    def load_notifications
      counts = track("notifications")
      Array(@data[:notifications]).each do |row|
        guard("notifications", counts, row[:title]) do
          notification = Notification.find_or_initialize_by(title: row[:title], event: row[:event])
          created = notification.new_record?
          notification.update!(row.except(:title, :event))
          counts[created ? :created : :matched] += 1
        end
      end
    end

    def load_webhooks
      counts = track("webhooks")
      Array(@data[:webhooks]).each do |row|
        guard("webhooks", counts, row[:name]) do
          webhook = Webhook.find_or_initialize_by(name: row[:name])
          created = webhook.new_record?
          webhook.update!(row.except(:name))
          counts[created ? :created : :matched] += 1
        end
      end
    end

    # Append-only audit log: a row is matched on its timestamp, type and email.
    def load_consents
      counts = track("consents")
      Array(@data[:consents]).each do |row|
        guard("consents", counts, "#{row[:type]} #{row[:email]}") do
          next counts[:skipped] += 1 if row[:created_at].nil? || row[:type].blank?

          if Consent.exists?(created_at: row[:created_at], type: row[:type], email: row[:email])
            counts[:matched] += 1
          else
            Consent.create!(row)
            counts[:created] += 1
          end
        end
      end
    end

    # Only OpenAppointments ODS backups carry assistants and admins (10to8
    # exports have no such sheets).
    def load_assistants
      return if Array(@data[:assistants]).empty?

      counts = track("assistants")
      role = Role.find_by!(slug: Role::ASSISTANT)
      provider_ids = User.providers.pluck(:name, :id).to_h
      upsert_staff(@data[:assistants], counts, "assistants", User.assistants, role) do |assistant, row|
        Array(row[:providers]).filter_map { |name| provider_ids[name] }.each do |provider_id|
          AssistantProviderLink.create!(id_users_assistant: assistant.id, id_users_provider: provider_id)
        end
      end
    end

    def load_admins
      return if Array(@data[:admins]).empty?

      counts = track("admins")
      role = Role.find_by!(slug: Role::ADMIN)
      upsert_staff(@data[:admins], counts, "admins", User.admins, role)
    end

    def upsert_staff(rows, counts, phase, scope, role)
      existing = scope.to_a.index_by { |user| user.email.to_s.downcase }
      rows.each do |row|
        user = existing[row[:email].to_s.downcase] if row[:email].present?
        if user
          counts[:matched] += 1
          restore_password(user, row[:password_hash])
          restore_sync_settings(user, row[:sync])
        elsif @create_providers && row[:email].present?
          user = guard(phase, counts, row[:name].presence || row[:email]) do
            created = User.create!(
              name: row[:name], email: row[:email], phone_number: row[:phone],
              timezone: row[:timezone].presence || "Europe/London", role: role
            )
            created.create_settings!(
              username: row[:username].presence || row[:email].split("@").first,
              password: row[:password_hash].presence || Passwords.hash(SecureRandom.base58(12)),
              notifications: false,
              **(row[:sync] || {})
            )
            yield(created, row) if block_given?
            created
          end
          next unless user

          counts[:created] += 1
        else
          counts[:skipped] += 1
        end
      end
    end

    def load_customers
      counts = track("customers")
      counts[:do_not_contact] = 0
      role = Role.find_by!(slug: Role::CUSTOMER)
      @customer_ids = {}
      known = {}
      User.customers.find_each do |user|
        user.customer_keys.each { |key| known[key] ||= user.id }
      end

      @data[:customers].each do |row|
        keys = User.customer_keys(row[:name], row[:email], row[:phone])
        existing_id = keys.lazy.filter_map { |key| known[key] }.first
        if existing_id
          counts[:matched] += 1
          @customer_ids[row[:ext_id]] = existing_id
          next
        end

        if row[:name].blank?
          counts[:skipped] += 1
          next
        end

        customer = guard("customers", counts, row[:name]) do
          User.create!(
            name: row[:name], email: row[:email], phone_number: row[:phone],
            address: row[:address], city: row[:city], zip_code: row[:zip], notes: row[:notes],
            do_not_contact: row[:do_not_contact].present?,
            custom_field_1: row[:pronoun], custom_field_2: row[:access],
            custom_field_3: row[:custom_field_3], custom_field_4: row[:custom_field_4],
            custom_field_5: row[:custom_field_5], language: row[:language],
            timezone: row[:timezone], role: role
          )
        end
        next unless customer

        counts[:created] += 1
        counts[:do_not_contact] += 1 if row[:do_not_contact]
        @customer_ids[row[:ext_id]] = customer.id
        keys.each { |key| known[key] ||= customer.id }
      end
    end

    def load_appointments
      counts = track("appointments")
      provider_ids = @provider_ids || match_existing_providers
      customer_ids = @customer_ids || match_existing_customers

      @data[:appointments].each do |row|
        provider_id = provider_ids[row[:staff]]
        if row[:unavailability]
          load_unavailability(row, provider_id, counts)
          next
        end

        service_id = service_ids[row[:service]]
        customer_id = customer_ids[row[:customer_ext_id]]
        if provider_id.nil? || service_id.nil? || customer_id.nil?
          counts[:skipped] += 1
          next
        end

        status = ten_to_eight_status(row[:status])
        if already_loaded?(provider_id, customer_id, row[:start], status)
          counts[:matched] += 1
          next
        end

        appointment = guard("appointments", counts, "#{row[:staff]} / #{row[:customer_ext_id]} @ #{row[:start]}") do
          Appointment.create!(
            id_users_provider: provider_id, id_users_customer: customer_id,
            id_services: service_id, start_datetime: row[:start], end_datetime: row[:end],
            notes: row[:note], location: "", book_datetime: Time.now,
            appointment_status: status,
            payment_method: row[:payment_method], payment_reference: row[:payment_reference], paid_at: row[:paid_at]
          )
        end
        next unless appointment

        counts[:created] += 1
      end
    end

    # A row for the same stylist, customer and start counts as this one only when
    # both hold the slot or both freed it: a booking whose length changed keeps a
    # Rebooked row at its own start time, and the two are separate rows.
    def already_loaded?(provider_id, customer_id, start, status)
      rows = Appointment.where(id_users_provider: provider_id, id_users_customer: customer_id, start_datetime: start)
      freed = AppointmentStatus::FREE_SLOT_KINDS.include?(status&.kind)
      (freed ? rows.where.not(id: rows.active.select(:id)) : rows.active).exists?
    end

    # Busy time from an ODS backup: provider, times, type by name and group.
    def load_unavailability(row, provider_id, counts)
      if provider_id.nil?
        counts[:skipped] += 1
        return
      end
      if Appointment.unavailabilities.exists?(id_users_provider: provider_id, start_datetime: row[:start])
        counts[:matched] += 1
        return
      end

      created = guard("appointments", counts, "#{row[:staff]} busy @ #{row[:start]}") do
        Appointment.create!(
          id_users_provider: provider_id, is_unavailability: true, start_datetime: row[:start], end_datetime: row[:end],
          notes: row[:note], location: "", book_datetime: Time.now,
          unavailability_type: UnavailabilityType.resolve(row[:unavailability_type]), unavailability_group: row[:unavailability_group]
        )
      end
      counts[:created] += 1 if created
    end

    # A 10to8 booking that was moved stays as a Rebooked row next to its new time,
    # which is the Rescheduled kind here. ODS backups carry the same name where an
    # earlier 10to8 import created it. Other statuses match by name.
    def ten_to_eight_status(name)
      name == "Rebooked" ? AppointmentStatus.of("rescheduled") : AppointmentStatus.resolve(name)
    end

    # Ext-id map for an appointments run without the customers phase: match the
    # export's customers against the DB the same way load_customers does.
    def match_existing_customers
      by_email = {}
      by_name_phone = {}
      User.customers.find_each do |user|
        by_email[user.email.to_s.downcase] = user.id if user.email.present?
        by_name_phone["#{user.name.to_s.downcase}|#{user.phone_number}"] = user.id
      end
      @data[:customers].each_with_object({}) do |row, map|
        id = row[:email].present? ? by_email[row[:email].downcase] : nil
        id ||= by_name_phone["#{row[:name].to_s.downcase}|#{row[:phone]}"]
        map[row[:ext_id]] = id if id
      end
    end
  end
end
