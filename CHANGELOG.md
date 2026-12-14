# Changelog

The about page lists these notes; every release needs a section here matching
CloudronManifest.json.

## 4.3.1

- Fixed: on Messages > Notifications, a template just added with Add or just saved showed the sections of every event at once (the "Send a number of days before" timing, the cancellation choice, the extra question tick boxes) until the Event was changed again. Only the sections of the chosen event show now. Nothing was sent differently: the extra sections were ignored.

## 4.3.0

- Notifications: a new event, "Customer answered an extra question". It is sent when a client fills in a new answer to one of the booking questions (for example access needs) on the booking page, to the stylist of that booking and, if ticked, the admins and assistants. Each template has a tick box per question, all ticked to start with, and "Only send notification if answer is [ ] characters or more" to skip answers such as N/A or no. The new token {{New Answers}} lists just the answers filled in, one "Question: answer" per line. A client who already has an answer on record keeps it, so booking again does not send it twice.
- Busy time dialog: a new busy time opened from Add lands on the first day every ticked stylist is free, as a new appointment does. Before, it stayed on today even when today had no free time left. Dragging on the calendar still opens it on the dragged day and time. With "Allow overlapping with existing appointments" ticked the Start field now opens empty rather than set to the next hour.
- Calendar: dates follow the Date Format and Date display settings (Settings > General). The Day view title is written in the chosen style, so a style with the day of the week gives for example "Mon 14 Dec 2026"; the Week view title is the range in the same style without day names, its columns name the month unless the display is numeric, and the Month view title shortens with the short styles. The appointment popover, the working plan exception popover, the list of repeat dates that could not be booked and the working plan exceptions list use the same style.
- Import: a 10to8 booking whose length or service was changed without moving its time is exported as a Rebooked row and a Booked row at the same start. The import took the second for a duplicate of the first and left the booking out, freeing its slot. Both rows now load. The same check protects a backup restore.

## 4.2.0

- Fixed: adding a break to a one-off working day (a working plan exception) stopped the public booking page loading with "Content missing" for every service. Breaks on one-off days are now saved in the shape the availability engine reads.
- Calendar and List: the details popover closes when you click anywhere else on the page, and from an x in its top right corner. The Close button has gone from its row of actions.
- Delete Appointment dialog: opens with a bold warning that deleting, rather than cancelling, removes the appointment from the calendar and the client's history.
- Calendar and List: a No Show is faded like a cancellation (without the strikethrough), and any status other than Booked is named after the title, for example "Naia - C2 (No Show)".
- Inbox: an email the receiving server refused (a bounce) now shows as a red row reading "Could not deliver to" the address, under the client's name with a link to their page, with the subject of the email that failed and the server's reason. The email itself is marked Failed in the Messages log and on the client's messages tab. Before, a bounce appeared as an unknown sender called MAILER-DAEMON and the email stayed marked Sent.

## 4.1.0

- Busy time dialog: the same free slot picker as the appointment dialog, following the ticked stylists. The date picker marks the days with a time at which every ticked stylist is free for the length, and Free times lists those times every 15 minutes; picking one sets the start. A tick box, Allow overlapping with existing appointments, swaps the list for the plain start field for holidays, sickness and anything that deliberately covers bookings; editing a busy time that sits on booked time opens with it ticked. The End field is replaced by Duration (Minutes): a calendar drag still gives its length, a new busy time starts at 30 minutes. Until a stylist is ticked the other fields and Save are greyed out. Editing a team busy time keeps its own slot for everyone in it.
- Waiting list: email only. The signup form no longer asks for a phone number and the list page shows the email alone. Booking the service now takes the customer off the list, and a second signup is refused, whatever the case of the email typed; before, a capital letter kept them on the list and the notices kept coming.

## 4.0.0

- Appointment dialog: a free slot picker finds the time. The date picker marks the days on which the stylist has a gap for the length (a dot), shows busy working days in a mid grey and closed days in a lighter grey, and lands on the first day with a free slot. Choosing a day lists its free start times in a Free times dropdown, at the service's step; picking one sets the start. Other time shows the plain start field for meetings, times off the grid or deliberate double booking. Staff booking ignores the public notice and future booking limits. Editing keeps the appointment's own slot in the list.

- Book again opens this dialog straight away for the same client, service, stylist, length and notes, with the picker finding the slot. The 3.9.0 notice and free slot click are gone.

## 3.9.0

- Appointment dialog: a client without a language set (everyone brought over from 10to8) no longer makes the dialog ask for one; the default language is used and filled in for existing clients.

- Calendar: closed hours and breaks are shaded a clearly darker grey, so free time stands out.

- Book again: the appointment popover (Calendar and List) has a Book again button. A notice asks for a free slot; the next free slot clicked, on the Calendar or the List, opens a new booking there for the same client, service and length, with the notes carried across. Closing the notice or pressing Escape stops the pick.

## 3.8.0

- Busy time: Unavailability is now called Busy time and has types with their own colours (Meeting, Time off, Admin, Travel to start; add your own under Business settings > Busy Time Types). One busy time can cover several stylists at once, with a row each that are edited and deleted together; the calendar, List, Free and the calendar feed show the type. Backups keep busy times, and a rake task turns a service that was used for meetings into typed busy time.

- Free page: Reset sits at the left and is faded while the booking window is shown, the dates sit in the centre, and the line repeating the dates has gone.

- Services: a "Bookable By Public" option under Hide From Public, on for every service. Turned off, the service still appears on the booking page with its description, but Next stays on it and clients cannot book it online; staff book it in the backend as before.

- Service categories: a category's panel lists its services, each a link to the service's own page to view or edit it.

- Free page: From and To dates choose the range shown, reloading the free slots in place; a Reset button lights up when the dates differ from the booking window and puts it back.

- List and Free print as a plain black and white day list: the header, filters and buttons are left out, each date and stylist block stays together on the page.

- Services: the description is a rich text field (headings, bold, lists, links), shown with its formatting on the booking page. Descriptions written before keep their line breaks.

## 3.7.1

- The Phone box on the SMS Gateway settings page shows when the phone last checked in; in 3.7.0 it showed a "Could not reach the gateway server" error instead.

## 3.7.0

- Calendar: the Day view gives every stylist working or booked that day a column of their own, in name order, with their colour beside their name. Columns keep a readable width and the day scrolls sideways when they do not fit, the hours staying in view, so an admin can look along one hour and see who is free. Each column is greyed by its own stylist's hours and breaks. A slot picked in a column starts an appointment for that stylist; an appointment moves to another stylist by editing it, not by dragging. The view last used (Day, Week or Month) is remembered in the browser
- Messages: texts sent through the SMS Gateway now show what the phone did with them. Sent means the gateway server accepted the text; Delivered means the phone reported the receipt; a text the phone could not send turns Failed with the phone's reason, and appears on the Activity page as a failed message. The gateway's message id is kept on each text. The SMS Gateway settings page shows when the phone last checked in and how many texts are waiting for it, with a warning when the phone has not checked in for five minutes. The delivery and failure webhooks are registered whenever the gateway is active; Receive replies governs only the replies webhook
- Messages: a mobile typed without its leading 0 (ten digits) is read as a number in the default country, so its texts go out instead of failing as outside the country
- Fix: the calendar's unavailability, break and custom textures were missing on live (the stylesheet pointed at a path that did not exist)
- Fix: the header's eight menu items wrapped onto a second row between 768 and 991px
- Calendar: the calendar library is FullCalendar Premium under its GPLv3 option, which the stylist columns need; Week and Month views are unchanged

## 3.6.0

- List: under each appointment a small line shows the customer's answers to the booking questions (pronoun, access needs) and the notes on the appointment
- Free: a new page for admins between List and Calendar, the List page filtered to the Free for appointments rows for every date in the booking window, stylist by stylist; days and stylists with nothing free are left out, and a free slot opens the appointment dialog as on List
- Activity: each kind has its own badge colour (Booked green, Changed blue, Cancelled yellow, Deleted red), a person icon beside the chat icon opens the customer's record, and the joining words of each line (for, with, to, by, Status, Reason) sit back so the names and times stand out

## 3.5.1

- Activity: a new admin page listing what the system did, newest first: appointments booked, changed, cancelled or deleted, with who did it (a staff member by name, a client on the booking page, or the API), every message sent, failed or received including reminders, waiting list signups and the launch-day reminder marking. Filter by kind, reload every minute. Live already reported 3.5.0 from an interim build, hence 3.5.1
- Fix: the Turnstile captcha check on the login, recovery and booking pages failed every time since 3.3.0, and Stripe calls, webhook deliveries and SMS sending failed the same way, because the server never loaded its HTTP client once the calendar sync gems that used to load it were removed. Every module that makes HTTP calls now loads it itself

## 3.4.0

- Payments

## 3.3.0

- Calendar: the Feed dialog shows how far the feed reaches, days back and days ahead, and saves a change
- Security: Rails and its libraries updated to versions without known vulnerabilities

## 3.2.5

- Messages: QuickSMS joins the providers: sending through its Messaging API, received messages through a signed inbound webhook, with the usual Active, Receive replies, Default and Test setup controls
- Messages: every provider page has a Test setup section with Test credentials and Test sending; both use the values in the form as they stand, so edits are checked before saving. Email reports sending and receiving separately with the server's error. The Send Test SMS button, which used the saved credentials, is replaced
- Messages: a provider can be made the Default on its settings page; it is pre-selected when sending from a customer's page and badged in green on the Providers list
- Calendar: the Google Calendar and CalDAV sync integrations are removed. The calendar feed stays, and the Add to Google Calendar button on the confirmation page stays with its switch now on Booking settings. Stored Google tokens and CalDAV passwords are cleared on upgrade
- Notices: a Booking Notice - After Confirmation shows on the page confirming the booking, after the details-sent text
- Booking: step 5 is headed "Confirm Your Appointment"
- Messages: once a customer's appointment has happened, their unread messages are marked read; the Inbox is unaffected
- Waiting list: the signup on the date step shows only when nothing in the booking window can be booked for the chosen service and stylist
- Booking: the confirmation step notice sits above the Back and Confirm buttons, as on the service and stylist steps

## 3.2.4

- Booking: Confirm waits for the captcha check and asks for it again when the page has sat idle too long, and a double tap on Confirm no longer sends the booking twice
- Import: a 10to8 service whose name has drifted from the configured one ("S2. Colour 2 hours", a double space, a missing O-code) links to the configured service by its code instead of creating a copy
- Booking: service, category and stylist pictures on the cards show in full as squares instead of being cropped top and bottom
- Booking: in cards mode, choosing a category shows the category's description under the category cards and scrolls to it, so the explainer is read before the service list
- Notices: the Booking Notice becomes one notice per booking step (service, provider, date/time, customer details, confirmation), each shown on its step whenever it has content; the display switches and the {{Booking Notice}} message token are gone, and existing text moves to the steps it was shown on
- Minor fixes include: automated requests that ask the booking page for JSON, or send a forged Client-IP header, get a plain refusal instead of a crash report

## 3.2.3

- Appointments: Messages in the List's appointment details opens the client's messages page instead of "Content missing"

## 3.2.2

- Minor fixes include: the Add to Google Calendar button on the booking confirmed page shows its icon

## 3.2.1

- Appointments: only admins and assistants can delete an appointment; stylists cancel
- Email: password resets and every other application email go through the SMTP server set on Messages > Settings when one is configured
- Minor fixes include: the booking page embedded on the website reports its height to the page again, so the frame fits the content

## 3.2.0

- Stylists: an About & Services tab holds the picture, About, Description of services and the services list; stylists edit their own on the Account page, where they also see the services they offer
- Stylists and Services: the heading names the record, the tabs sit at its right, and a Booking Link button opens the booking page with that stylist or service already chosen
- Appointment dialog: a Duration (Minutes) field replaces the end date and time; picking a service sets it to the service length
- Notification emails: web addresses in the text, such as the link to change an appointment, are clickable
- Messages: a message typed on the customer page goes out as written, with no name or company sign-off
- Minor fixes include: Username and Password sit directly under Email on the Stylists, Admins and Assistants pages; a hint under Notes says they are only seen by staff logins; the phone status bar takes the colour of the top bar; the release notes are no longer shown on the About page

## 3.1.0

- Calendar and List: Stylists and Services are tick-box dropdowns so several can be shown together; appointments get the stylist's colour edged with the service colour
- Calendar: one Feed button covers Calendar Feed and Enable or Disable Sync
- Customers: a Do not contact tick box that stops automatic notifications, set by the 10to8 import
- Booking: the cancel reason is optional unless the cancellation is late; with Any Stylist the confirmation step names the stylist
- Settings: Company Address for calendar invites, and switches to include Locations and Meeting Links on appointments, off by default
- Repeating appointments are for admins and assistants only

## 3.0.1

- List: option to show 1, 3 or 7 days of appointments
- Customers: customers with unread messages are shown at the top of the list
- Minor fixes include: progress bar for at the top of the page; logo links to list, user name to account

## 3.0.0

- List view is the default view and is a single column with appointments
- Customers: customers have their own message view
- Import: 10to8 appointments come in as rescheduled
- Improvements to Calendar, List, Message settings, Do not contact, Manage data - see tickets for full changelog

## 2.5.0

- Messages: fresher look with messages as chat bubbles with colour based on the provider
- Inbox: Completely reorganised - each message can be marked done and moved into the archive when it has been seen or actioned, the Inbox also includes messages that aren't matched to any customers
- Customer: messages open with the latest message visible and only show messages since the last appointment with a button to load older ones

## 2.4.0

- Notifications: click a token to insert it
- Notifications: new tokens {{Customer Extra Questions}}, {{Customer Notes}} and {{Appointment Notes}}
- Notifications: prompt for unsaved changes and allow editing multiple notifications at once
- Inbox: inbox is for admins only, mark each message Done when dealt with
- Messages: admins can delete messages
- Messages: a reply from an email or phone several customers share goes to the one with the next appointment (else the most recent) - Inbox lists all customers and an admin can move the message
- Business Logic: Release time sets the hour at which new appointments are available
- Customers: the appointment list shows status: grey for cancelled or rescheduled
- Customers: All phone numbers are stored in international format (+1...) for faster matching
- Messages: quoted text is removed from old replies
- Speed improvement: finding free times is faster
- Settings: menus reordered

## 2.3.1

- Bug fix: updating to 2.3.0 deleted data including logins

## 2.3.0

- Booking: customers can book more than one appointment on the same day
- Booking: a customer is refused a second booking that overlaps one they already have, not only one that covers it completely
- Appointments: new view Working Providers shows providers with appointments that day
- Appointments: shrink view so six providers are visible on a screen
- Bug fix: Appointments doesn't show the calendar above it
- Services hidden from the public can be booked by staff
- Business Logic: the future booking limit can be set as low as 1 day (15 previously)
- Calendar: buttons wrap to two rows
- Calendar: Cancel is only shown until the end of the appointment
- Notices: easier to read on the admin page
- Bug fix: appointments save with any minute, not just 5 minute intervals

## 2.2.0

- Waiting List: customers can join a waiting list at the time step if no services are available
- Calendar Feed: a button on the calendar page gives each provider a private link to subscribe to their appointments in Google Calendar, Apple Calendar or Outlook
- Login: repeated failed logins are refused for 15 minutes and an admin email is sent
- General Settings: Date display has more option including day and month names
- Calendar: each provider has a colour with a legend when viewing all providers
- Working plan exceptions: a Time off row for part of a day off, saved as a break
- Appointments view shows working plan breaks
- Messages > Settings: Vary each SMS adds a short code so no two texts are identical for SMS Gateway and other providers that might ban multiple messages that are the same
- Notices page has a Fully Booked Notice, shown on the booking steps when the chosen service or provider has no free appointments
- Bug fix: the notices are cleaned of unsafe HTML however they are saved
- Bug fix: the late cancellation hint no longer says the window must fit inside the booking window
- Bug fix: saving the account page with Timezone Support off keeps the default timezone for the session
- Bug fix: Company logo is served as a cacheable image so pages load faster after the first visit
- Minor: The app logo is no longer attached to every message email

## 2.1.0

- Reports: Customer Report added and Appointments Report has more detail
- Customer page: Message box is now multi-line - enter sends, shift-enter adds a line
- Inbox and Unknown Inbox: improved layout with message more easily readable on all screen widths, quoted email content is dropped so you only see the latest contents
- Customer page: Messages are full width at the bottom of the page, the message box is now larger and {{Customer Message Link}} template fields in messages allow linking straight to the customer message section
- Message Settings > Enable notifications has a Debug setting to allow all messages to be routed to one number or email address for testing
- A new Customer Message Received event in Notifications tells the provider (the one with their next appointment, or their last) when a message comes in by email or SMS
- Timezone Support: Toggle in general settings to turn on or off timezone support for booking
- Business Logic: the late cancellation window no longer has to fit inside the booking window
- Data Retention period moved to General Settings
- Booking Notice: Added to display extra info on the date and time and customer info steps
- Admin interface improvement including custom logo and better tablet layout
- User lists show the name and contact details on one line with tighter spacing, so more people fit on the screen

## 2.0.0

- The views are converted from jQuery scripts to standard Rails views
- Pages load with Turbo Drive
- Appointments and the Admin interface are rendered with Turbo Frames
- Login and accounts and other accessories are rendered as plain forms
- An appointment clash shows in the dialog with a save-anyway option
- Filters now live in the address bar
- Every day's free hours arrive on the time step so browsing days is instant even on a slow connection - a slot taken in the meantime returns to the times with a message that someone else has taken it
- On the time step the timezone select relabels the hours
- Blocked period dates use the browser's date and time picker
- Longer lists page 20 items at a time
- Saving an appointment refuses a provider who does not offer the chosen service
- Import fixes
- Browser tests cover every converted page

## 1.9.0

- Repeating appointments - these can only be added by providers, assistants or admins
- Reports added under Data Settings
- New Inbox view on the navigation bar with number of unread messages for a provider
- Incoming messages stay unread until someone marks them read
- Option to send messages for late cancellations
- Cancelled appointments are kept, with their status changed, instead of being deleted
- Settings for minimum time an appointment can be made before it starts and late cancellation window time
- The booking page's cancel appointment button says Cancel, as its hint text does, instead of Delete
- Calendar and Appointments pages have a Statuses tick-box filter
- Minor fixes: navigation bar looks better on tablets; appointment status labels are backed up; important statuses can only be renamed, not deleted

## 1.8.0

- Calendar view divided into Appointments (a table view) and the traditional Calendar view and the Appointments view has been improved with better filters and navigation
- Appointments view only shows working providers with a list of providers not working on that day at the top
- Improvements to provider working plans: buttons for adding holidays and overtime are clearer in a provider working plan; working days added inside a longer unavailable period are shown correctly in the admin interface
- Backup improvements: backups are now shown in the spreadsheet in the order they are saved in, backups covers message templates, webhooks and more settings - note the backup can contain passwords and other authentication data so store it securely
- Fixed Timezone: new option under general settings to use the default timezone everywhere
- Messages and notification settings moved to the cog menu with the other settings
- Message Settings can email a report to admins when a message fails to send
- robots.txt blocks AI crawlers (Ultimate AI Block List v1.8)
- The browser warns before leaving a page with unsaved changes
- Minor fixes: pictures save correctly when adding a provider; settings side menus indicate the current page; 10to8 import matches existing providers by name as well as email

## 1.7.0

- General Settings can rename Provider and Service (e.g. Stylist) across the English interface

## 1.6.4

- Crash reports are emailed to the administrator

## 1.6.3

- Hidden providers added to backup and restore

## 1.6.2

- Message button on the calendar opens the customer page scrolled to the conversation panel

## 1.6.1

- The Messages button on the calendar appointment popover shows the customer's unread message count in a bubble
- Fix 406 Not Acceptable on mobile and other unrecognised browsers (the rails browser version guard is gone)
- Messages button in calendar neater

## 1.6.0

- Private booking links: private providers and services (and hidden categories) can now be booked through their direct booking link while staying off the public booking page - a private provider's link locks the wizard to that provider and their services
- Rescheduling appointments on private providers or services now works
- Saving a provider, service, customer, admin, assistant or category with a duplicate email or other server error now shows the error instead of pretending it saved
- Calendar appointment popover shows the customer custom fields (for example pronouns and access needs) and has a Messages button that opens the customer conversation
- New installs default the confirmation notification to "Your appointment is confirmed"

## 1.5.2

- Fix the text editor toolbar buttons showing as empty grey squares on the legal contents and other editor pages

## 1.5.1

- SMS Gateway page now has step by step setup instructions, validates settings when you save and has a Send Test SMS button
- Default country code setting converts local numbers for SMS - each SMS provider can be restricted to only sending to default-country phones
- SMS numbers normalise to E.164 format when sending for customer who type local numbers in the booking form

## 1.5.0

- SMS through your own Android phone: new SMS Gateway provider (sms-gate.app private server) with sending, signed incoming webhooks and one-click webhook registration

## 1.4.1

- Minor fixes for receiving email through a Cloudron server and viewing customer records

## 1.4.0

- Captchas: there is now one control on the Integrations page, you can select ALTCHA or Cloudflare Turnstile and activate it for customer booking and/or provider logins
- Integrations page now shows what is active
- New Umami Analytics integration
- Theme page: live preview cards for every theme and a Custom CSS section for changing the theme
- Backups: export creates an ODS and an images zip to download separately, the five newest are kept for admin download
- Import: settings, assistants, admins and staff passwords restore with images being imported from an optional separate zip
- Card booking revamp: pick a category then a service, categories can be hidden, four cards per row, pictures processed to 400x400 with White Border or Zoomed styles per set
- Drag to reorder services, categories and providers, with the order used on the booking page
- Booking wizard polish: themed Next buttons, description pictures in the dropdown view, back navigation starts a step over
- Admin header and footer tidy up

## 1.3.2

- Fix Internal server error from captchas
- Security: update Rails to 8.1.3.1 for the Active Storage variant processing vulnerability (CVE-2026-66066)

## 1.3.1

- Secretaries are now called Assistants throughout, including all translations
- Former /secretaries URLs and the /api/v1/secretaries endpoints keep working as aliases
- Bulgarian translation fixes

## 1.3.0

- Unguessable booking link slugs for services and providers with a Regenerate Link button
- Booking wizard: clickable step indicators with completion checks, provider-first option, hideable order switch and Powered by credit
- Service and provider pictures and descriptions under the booking dropdowns; provider About and Description of services fields
- Improvements to zip import
- Confirmation page links to the company website and allows the customer to download an ics file; the ics file is attached to confirmation emails
- Longer text custom fields, taller notes, alphabetical admin lists, customers by last interaction
- Embedding: login button hidden in iframes, WordPress embed boxes, frames shrink as well as grow
- Backend footer spread evenly; release notes on the about page

## 1.2.0

- Messages: unified notifications system with templates, audiences, channels and logs; incoming email; SMS provider settings
- Seven new themes with brand colours, suggested palettes and live accessibility checks on new Theme settings page
- Manage data: ODS export, ODS/CSV import, database reset

## 1.1.1

- Ten new features: OpenAppointments branding, single name field, service-first wizard, cards display with pictures, phone or email rule, Cloudflare Turnstile, 10to8 import page, Outline theme, iframe embedding, new app icon

## 1.1.0

- Cloudron packaging fixes

## 1.0.0

- Port of Easy!Appointments from PHP to Rails
