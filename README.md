# Deploy and Host ChurchCRM on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/churchcrm?referralCode=sLjDXb&utm_medium=integration&utm_source=button&utm_campaign=churchcrm)

[ChurchCRM](https://github.com/ChurchCRM/CRM) is free, open-source church management software: people and families, groups and ministries, events and attendance, giving, pledges and deposits, volunteers, reports and a member portal, in 49 languages. This template runs ChurchCRM 7.9.0 (the official image, pinned) with its own private MariaDB database. The database is installed and the administrator password set before the site opens.

## About Hosting ChurchCRM

- **No setup wizard, no default password.** ChurchCRM's configuration is written from the service variables on every start, so the `/setup` wizard is never offered (and its path is closed). The database is installed from the command line before Apache opens, and the `Admin` account gets the generated `CHURCHCRM_ADMIN_PASSWORD` instead of the `changeme` published in ChurchCRM's documentation. If that default ever still works, the site stays closed.
- **Two services.** ChurchCRM on Apache with PHP 8.5, and MariaDB 11.4 on the private network with no public port. Person and family photos, the church logo and letterhead, the giving-statement signature and community plugins are kept on the ChurchCRM volume at `/var/lib/churchcrm`; everything else lives in MariaDB on its own volume.
- **Closed by default.** Self-registration, the member portal sign-in and the public calendar feed are off (ChurchCRM's defaults). Pages and the API need a signed-in user; the few public endpoints (self-registration, the calendar feed) stay refused until you switch them on. Photos are served only through the signed-in API, never straight from the volume.
- **A clear page instead of a crash loop.** If the volume is missing, a variable is unusable or the database refuses the credentials, the service shows a page that says what to fix and touches nothing.

## Common Use Cases

- A church office keeping its member and family directory, with photos, in one place
- Sunday school, small groups and ministries with their rosters and attendance check-in
- Recording giving and pledges, preparing deposits and sending year-end giving statements
- Event calendars, volunteer scheduling and reports for the church council

## Dependencies for ChurchCRM Hosting

- MariaDB (included)

### Deployment Dependencies

- [ChurchCRM source on GitHub](https://github.com/ChurchCRM/CRM)
- [ChurchCRM documentation](https://docs.churchcrm.io/)
- [Official ChurchCRM Docker image](https://hub.docker.com/r/churchcrm/crm)
- [Template source on GitHub](https://github.com/two-workspaces/churchcrm)

### Implementation Details

**Sign in.** Wait for the first deploy to finish and open the service's domain. The username is `Admin` and the password is `CHURCHCRM_ADMIN_PASSWORD` from the ChurchCRM service's **Variables** tab. ChurchCRM doesn't force a new password at the first sign-in, because the generated one is already private; it opens **Set Up Your Data**, which asks for your church's name, address and phone first. Change the password from your account menu, then add a user for each staff member under **Admin > System Users**. Editing the variable later has no effect on the account. After five wrong passwords in a row ChurchCRM locks an account for a while (its own default).

**Custom domain.** Add it to the ChurchCRM service in Railway, then set `CHURCHCRM_URL` to `https://your-domain/` (with the trailing slash) and redeploy, so links in emails and reports use it.

**Email.** ChurchCRM sends password resets, birthday greetings, volunteer reminders and newsletters through SMTP, set under **Admin > Email Settings**. Railway opens outbound SMTP only on the Pro plan. On Free, Trial and Hobby, use an email provider that accepts SMTP on a port Railway allows, or upgrade; without email, everything else works.

**Scheduled jobs.** The template runs ChurchCRM's timer jobs (reminders, queued email, retention) every hour, as upstream recommends.

**Upgrades.** ChurchCRM's code comes from the image, and its database upgrades itself at the next start after a new image. Take a backup first (ChurchCRM's own backup under **Admin**, or a MariaDB dump) as well as of the volume.

**Memory and cost.** Apache's worker count follows the service's memory limit, so the stack runs within the 0.5 GB Free plan limit per service. In tests with 0.5 GB and 1 GB per service, up to 24 signed-in users clicking through people, families, groups and finance pages, a 12-megapixel photo upload and a full backup, ChurchCRM peaked at 190 to 240 MiB and MariaDB at about 140 MiB, and both settled near 120 MiB. Allow about $2 to $3 a month for memory at that level, plus CPU, volume storage and traffic.

Notes and limits:

- Back up MariaDB and the ChurchCRM volume before upgrades: Railway volumes aren't a portable backup. ChurchCRM's own backup includes photos.
- ChurchCRM sends anonymous error reports, install and upgrade events and a daily heartbeat to its developers (no church data); its settings describe what is sent.
- Keep a single replica: the volume can only be attached to one.
- This template is independent of the ChurchCRM project. ChurchCRM and this template's wrapper files are MIT licensed.

## Why Deploy ChurchCRM on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying ChurchCRM on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.
