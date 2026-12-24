# Four Admin accounts: secure setup

One app, one backend, one database, four logins. No database change is needed for this.
Result wanted: your existing Admin, unchanged, plus three new Admins.

## 1. Before you start
1. Back up the database (see DEPLOY_HOSTINGER.md, step 1).
2. In phpMyAdmin, note the existing accounts. This shows no password and no hash:

       SELECT id, username, full_name, role, is_active,
              SHA2(CONCAT_WS('|', username, password_hash, full_name, phone, role,
                             is_active, must_change_password), 256) AS fingerprint
       FROM users WHERE deleted_at IS NULL ORDER BY id;

   Keep the result. Check the existing Admin shows role = admin and is_active = 1.

## 2. Create the three accounts
1. Sign in to the app as the existing Admin.
2. Menu > பயனர் மேலாண்மை (User management) > பயனர் சேர் (Add user).
3. Enter username, full name, phone (optional) and a temporary password.
4. **Turn ON the நிர்வாகி (Admin) switch.** It is off by default; off means Staff.
5. Press சேமி (Save). Do this three times.

Username: 3 to 50 English letters, digits, dot, dash or underscore.
Password: 8 to 72 characters with a letter and a number.
Use a different random temporary password for each person. Give it to that person directly,
not in a group chat. Never put it in a file in this project.

## 3. First sign-in
Each person signs in with the temporary password. The server refuses every other action until
they choose a new password.

## 4. Verify
1. Run the query from step 1 again. The existing Admin's fingerprint must be identical.
   The three new rows must show role = admin.
2. Sign in on four phones at the same time. Create an event on one and refresh the others.

## 5. If the existing Admin password is unknown
The old password cannot be read back (only a hash is stored). Set a new temporary one.
Needs SSH (or any trusted computer whose .env points at the same database):

    cd <path>/backend
    php tools/reset_admin_password.php --username=<existing username>

Type the temporary password at the prompt. Do not put it on the command line. If the host
does not allow hiding typed text, it is shown as you type, so run it in private.
The account keeps its id, username, name and Admin role. It is re-activated if it was off,
its sessions are signed out, and a new password is required at next sign-in.
Run it only for the account you mean: the tool works on any username.

If you do not know the username, the query in step 1 lists it.
If no Admin exists at all: `php tools/create_admin.php --username=<name> --full-name="<name>"`.

## Know before handing out Admin
All four have identical rights. Any Admin can deactivate, demote or reset the password of the
other three (not of themselves) and can cancel any event. Account changes are in the audit log.
Accounts cannot be deleted, only deactivated.
If two people edit one event, the first save wins and the second is asked to reload.
Cancelling does not check for a newer edit; the record is kept in the database.
