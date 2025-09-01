# qb-email (QBCore In‑Game Email)

Features
- `/email` opens Outlook‑style panel (Inbox + Reader)
- Login/Register with persistent sessions (7 days)
- Compose & send to other players via in‑game address (e.g. `name@citymail`)
- Settings: Appearance, Notifications, Signature, Account, Labels, Filters
- SQL persistence for accounts, sessions, emails, preferences, labels, filters

## Install
1. Put this folder in your `resources` and add `ensure qb-email` in `server.cfg`.
2. Import `sql/email_system.sql` to your DB.
3. Requires: `qb-core`, `oxmysql`.

## Commands
- `/email` — open the panel.

## Addresses
- Players register an address like `braiden@citymail`. Emails are delivered by address.

## Notifications
- Uses `QBCore:Notify` for popups. Swap to `okokNotify` if you prefer.
