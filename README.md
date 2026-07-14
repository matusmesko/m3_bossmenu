# m3_bossmenu

Company management tablet for the ox framework (ox_core + ox_lib + oxmysql).
Integrates with **m3_garages** (company vehicles) and **ox_banking** (account, invoices).

## Usage

- Walk to a configured location (`Config.Locations`) — a `[E] Open bossmenu` prompt
  shows, but **only** to a player whose active group matches the location's group and
  who holds the **highest grade** of that group.

## Pages

### Dashboard
- Company overview: on-duty count / total employees.
- Stats: account balance, employees, vehicles out, unpaid invoices (count + sum).
- Income chart: paid invoices per day over the last 7 days (SVG bars).
- Team structure: employees per position (SVG donut).
- Hire: closes the menu and lets you pick a nearby player (arrow keys + Enter);
  they are hired at the lowest grade.
- Announcement: sends an ox_lib notification to every employee currently on duty.

### Company settings
- Rename the company (updates `ox_groups.label`).
- Bank account number: enter another account number owned by the company to switch
  the active (default) account; all company accounts are listed with balances.
- Balance + group id.
- Rename positions (`ox_group_grades.label`).
- Account access: per-grade banking role (`viewer` / `contributor` / `manager` / none)
  written to `ox_group_grades.accountRole`.
- **Payroll**: Disabled / Automatic with an interval (5–1440 min), salary per position,
  and a "Pay out now" one-time button. Salaries are paid from the company account to
  employees who are **on duty** (active group = company, online). Each employee can
  have a payout account assigned in the Employees list (validated to belong to them);
  without one, their default personal account is used. If the company account runs
  out of money, the payout stops.

### Employees
- List with online / on-duty status.
- Grade dropdown (only for employees below your grade) and a Fire button with confirm.

### Vehicles
- All vehicles from `m3_garage_vehicles` owned by the group.
- Status: Parked (garage shown), Out, Impounded.
- "Min. rank" dropdown writes `use_grade`, which m3_garages already enforces on spawn.
- Custom Apple-style dropdowns (no native selects).

### Invoices
- All invoices sent from the group account (`accounts_invoices`), with
  Paid / Unpaid / Overdue status, recipient, issuer and due date.

## Admin: /groupmanager

Opens the group manager. Requires an ACE permission:

```cfg
add_ace group.admin m3_bossmenu.admin allow
```

- Create a group: id, display name, and a list of positions (row 1 = lowest,
  last row = boss) with optional banking role per position.
- Existing groups list with position/member counts and delete (removes the group,
  its grades and all memberships).
- **Edit a group**: rename positions, change banking roles, add a position (as the
  new highest), remove the highest empty position; set/change the boss menu
  **location** (type coords or "Use my position" — applied live to all players, no
  restart needed, stored in `m3_bossmenu_locations` which overrides config); and
  **assign the group to an online player** by server ID with a chosen position.
- Note: ox_core loads groups on startup — restart ox_core (or the server) after
  creating a group so it becomes usable in-game.

## Config

See `config.lua` — boss menu locations (group + coords + label), interaction key,
account roles, admin ACE + command name.

Payroll/locations tables (`m3_bossmenu_payroll`, `m3_bossmenu_salaries`,
`m3_bossmenu_accounts`, `m3_bossmenu_locations`) are created automatically on start
(also in `sql/m3_bossmenu.sql`). Everything else uses existing ox_core / ox_banking /
m3_garages tables.
