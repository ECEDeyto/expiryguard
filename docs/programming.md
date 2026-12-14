# ExpiryGuard: Programming requirements

This file is for the programming subject only.

| Requirement | Where |
|---|---|
| Pushed to GitHub | this repository (commands are in `README.md`) |
| Responsive on phone, laptop, desktop | Bootstrap grid and `table-responsive`; navigation collapses into a menu; some columns hide on phones (`public/app.js`) |
| Create, Read, Update, Delete | Products, Stock Batches, Categories, Users (Add, Edit, Delete); Alerts (acknowledge); actions on batches |
| PostgreSQL | `db/` |
| Very clean code, no repeated code | see below |

## Why the code is short

* `server/index.js` has **four generic routes** (GET, POST, PUT, DELETE). `server/resources.js` is one table that says which function or procedure each URL calls. Adding a new table needs one line there.
* `public/app.js` has **one generic list** (search, filters, paging, CSV, buttons) and **one generic form** (add, edit, record action). Each page is only a few lines in the `VIEWS` table.
* In the database, one view (`v_batch`) is shared by every batch query and one function (`fn_risk_level`) holds the risk rule.

## Tests and security

* **Automated tests:** `npm test` starts the server on port 3100 and checks 8 things: wrong and right login, 401 without a session, the login attempt limit (429), the dashboard and FEFO list, create/update/delete of a category, validation errors (400), role limits (an employee gets 403), and the change-password flow. The tests delete what they create. They need the database from `db/setup.sh` to be running.
* **Passwords:** stored as bcrypt hashes in PostgreSQL. Every user can change their own password (button in the top bar). Nothing in the repository is a real password: `ChangeMe123` and the `*_change_me` values are demo values to change.
* **Login protection:** 5 wrong passwords for one username from one address block that pair for 10 minutes.
* **Session secret:** set `SESSION_SECRET` in `.env`. If it is empty the server makes a random one for that run, so there is no secret baked into the code.
* **Headers and cookies:** `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, no caching of API data; the cookie is `httpOnly` and `sameSite`. Set `COOKIE_SECURE=true` when the site is served over HTTPS.
* **Product search list:** the "type to search, then click" list is built from plain elements, so it looks the same on every phone and browser.
