# UMSQuest Admin Web Portal

Web control center for UMSQuest. Uses the **same Firebase project** (`umsquest`) as the
mobile app: same Authentication users, same Firestore database.

## Stage 1: Admin authentication

How access works:
1. The admin types their email + password. Firebase Authentication verifies them.
   No credentials exist anywhere in this code.
2. The portal reads `users/{uid}` and requires `role == "admin"`.
   Anyone else is signed out immediately with "Access denied".
3. Firestore security rules (`firestore.rules`) enforce the same admin check on every
   write, so even a modified copy of this website cannot change data without the role.

## Setup

1. **Web app config:** Firebase Console → Project settings → General → Your apps →
   Add app → Web (`</>`), name it "UMSQuest Admin". Copy the config values into a new
   `.env` file (start from `.env.example`).
2. **Admin account:** Firebase Console → Authentication → Users. Copy the admin's **UID**.
3. **Admin role:** Firestore → `users` collection → document with that UID
   (create it if missing) → add field `role` (string) = `admin`.
4. **Rules:** paste `firestore.rules` into Firestore → Rules → Publish.
5. **Run:**
   ```
   npm install
   npm run dev      # http://localhost:5173
   npm run build    # production build in dist/
   ```

## Changing the admin password

Firebase Console → Authentication → Users → ⋮ next to the admin → **Reset password**
(sends a reset email). An in-portal "Change password" screen can be added in a later stage.

## Adding / removing admins

Set or remove `role: "admin"` on that user's `users/{uid}` document. Players cannot set this
field themselves; the rules block it.
