# Shared expenses (step 7): design

Status: **built**. Data, screens, pairing and transport A in 0.8.0; transport B in 0.9.0; transport B without a QR code in 0.9.6.

## What it does

You and one partner each keep your own private budget in your own app.
Only the expenses you **share** travel between your two phones.

- Add an expense as **shared**: say who paid and how it is split
  (50/50, "I paid for her", "she paid for me", or a custom %), chosen
  for each expense.
- **Your share counts in your own budget**, in a category you choose. A
  60 € dinner you paid, split 50/50, adds 30 € to your Food budget; the
  other 30 € is money she owes you.
- A **Shared** screen lists the shared expenses and the **balance**
  (for example "Your partner owes you 42,50 €"). **Settle up** records a payment that brings
  the balance back to zero.
- Both of you can edit or delete a shared expense. **Keeping beats
  deleting** (Roger, 22 Dec): a delete only wins over the version its
  author saw. If one of you deletes while the other edits without having
  seen the delete, the expense comes back on both phones. Otherwise the
  newest change wins, as with your own sync.
- Each shared expense shows the **original category** the payer chose
  ("Eating out"), on both phones, as a label. Her share still goes into
  "Shared" (you can move it), yours into the category you picked.

## Answers that shaped it (Roger, 22 Dec)

| Question | Answer |
|---|---|
| Does she keep her own private data? | Yes. Only shared expenses travel. |
| Do you share a Wi-Fi network? | Rarely during the day, so home-Wi-Fi sync is not enough. |
| How do you split? | It depends on the day: a choice per expense. |
| Does your share count in your budget? | Yes. |
| How do updates travel? | A: an encrypted file sent through any chat app (works anywhere). B: a direct link when you're together (any shared Wi-Fi or a phone hotspot). |

## How the two phones trust each other: partner pairing

Done once, in person, **without any network**:

1. Each phone shows a QR code with its partner key (a public key, see
   below), a random partner id and a name.
2. Each of you takes a photo of the other's QR code (the same photo
   reading the laptop pairing uses; no camera permission).
3. Both phones show the same 6-digit code, computed from both keys. You
   compare them and confirm. A different code means someone swapped a QR
   code, and pairing stops.

The partner key is a new **X25519** key pair made for this purpose (the
P-256 key of your device sync stays for TLS). From your private key and
her public key, both phones compute the same secret (**Diffie-Hellman**)
without it ever being sent. HKDF turns it into a 256-bit key used only
for shared-expense updates. The private key stays in secure storage
like the device key.

Only **one partner** at a time in this version. Unpairing deletes the
key; the shared expenses stay as history.

## What travels

Only rows of a new `SharedExpenses` table, never transactions, budgets,
categories or notes from your own data. A shared expense holds:

| Field | Meaning |
|---|---|
| syncId, changedAt, deleted | The usual sync columns (newest wins, deletes are flags) |
| title | Short text ("Dinner at Can Pep"), max 60 characters |
| totalCents | The whole amount, positive |
| date | The day |
| paidBy | The partner id of who paid |
| shareBp | The payer's share in hundredths of a percent (50 % = 5000, "I paid for her" = 0) |
| isSettlement | true for a "Settle up" payment (stored as a payment with a payer's share of 0) |
| categoryKey, categoryName, categoryIcon | The payer's category, as a label: the starter key (shown in each phone's language), the name as typed, the icon |
| deletedVersion | On a deleted row: which version was deleted (for "keeping beats deleting") |

What stays on each phone and **never travels**: the category you file
your share under, and the link to the normal transaction for your
share. She files the same dinner under her own category.

Your **laptop** gets the shared expenses through your normal device
sync, so it shows the list and balance too. Only phones talk to the
partner in this version.

## Your share in your budget

- When **you** add a shared expense, the app also creates (or later
  updates) a normal transaction for your share, in the category you
  pick in the form.
- When **her** expense arrives, your share goes into a category you
  chose once for her items (default "Shared", which you can change per
  item afterwards). A share of 0 € creates no transaction.
- Editing or deleting a shared expense updates or deletes the linked
  transaction on each phone.

**Balance:** for each expense, the person who did not pay owes
`total - payer's share`. Settlements count the other way. The balance is
always computed from the list, never stored, so it can't drift.

## Transport A: encrypted file through any chat app (first)

- **Send update** on the Shared screen makes a small file
  (`budget-shared-2026-12-22.bshare`) and opens Android's share sheet, so you can
  send it on WhatsApp, Telegram, email, anything.
- She opens it with **Import update** on her Shared screen (Android's
  file picker, as for backups: no storage permission).
- The file holds **all** shared expenses, deletes included, not only
  what changed. (The first idea was "changes since what she confirmed",
  but an edit synced in late from your laptop could carry an older stamp
  and be skipped.) A year of shared expenses is a few hundred rows, a
  few kilobytes once compressed, and importing the same file twice
  changes nothing.
- File layout: `BUDGETSH` magic, version, sender partner id, nonce,
  then AES-256-GCM ciphertext and tag; the header is authenticated.
  Only her phone has the key, so WhatsApp, a cloud backup or anyone who
  sees the file learns nothing but its size.

## Transport B: direct when together (second)

- **Exchange in person** on the Shared tab. Both phones are on the same
  network (any Wi-Fi, or one phone's **hotspot** with the other
  connected to it). One phone shows a QR code with its private address,
  a random port and its partner id; the other photographs it and
  connects (`lib/sync/partner_meet.dart`).
- Each phone sends the same encrypted update file as transport A, and
  merges the other's: one exchange, both directions. The visitor sends
  first; the waiting phone answers only after the visitor's file
  decrypted and merged, so a stranger who connects gets nothing.
- **No TLS of its own** (the first plan said mutual TLS). The files are
  already encrypted and authenticated end to end with the partner key,
  so TLS would add nothing but certificates the partner pairing never
  exchanged. Threat T15 in SECURITY.md.
- The waiting phone listens only while that screen is open, accepts
  only private addresses and one visitor at a time, and stops after the
  first exchange that succeeds.
- **Without a QR code (0.9.6, `lib/sync/partner_finder.dart`).** Open
  the screen on both phones. The phones find each other by themselves:
  one waits on a fixed port (47823) and announces itself on the Wi-Fi
  (mDNS, Android's `NsdManager`) under a name made from the pairing key;
  the other looks for that name and also tries the partner's address
  from the last exchange. Which phone waits is decided by comparing the
  two public keys, so both agree without talking. The QR code stays as
  the fallback (hotspot, another network, a router that blocks mDNS).
  Pairing says *who* the other phone is; this, like the QR code, only
  says *where* it is now.
- Guest Wi-Fi networks often stop devices from seeing each other; the
  hotspot always works.

## Security notes (for the audit, A)

- **No new Android permission.** A needs a share sheet; B reuses
  INTERNET and the private-address rule (T15).
- **New dependency for A:** `share_plus` (Flutter Community, no
  permissions) to open the share sheet. To be checked against
  SECURITY.md's dependency rules; the fallback is saving the file with
  the system file dialog and attaching it by hand.
- **New threat T14:** a shared update is forged, replayed or read by
  someone else. Defences: only the paired partner's key decrypts and
  authenticates it; replaying an old file changes nothing (newest wins);
  strict checks on every field (amounts, lengths, share between 0 and
  10000 bp) as for sync.
- **Known limit:** no forward secrecy. If someone stole her phone's
  partner key, they could read old update files they had kept. The files
  only hold shared expenses, and unpairing and pairing again makes a new
  key.
- **What your partner learns:** only the shared expenses, never your
  categories, budgets, income or other spending.

## Considered and left out

| Option | Why not (now) |
|---|---|
| Bluetooth | New "Nearby devices" (or location) permission, new attack surface, slow. The hotspot in B covers "phones close together". |
| Google Nearby | Needs Play services, which we avoid (see Q). |
| An internet relay server | Automatic anywhere, but a server to pay for, run and secure; breaks the "no server" rule. |
| Sharing her whole budget | You both wanted private budgets. |
| Several partners or groups | Not needed now; the table already uses partner ids, so it can grow later. |

## Plan

1. **Data:** `SharedExpenses` table (schema v8, migration test), the
   per-phone link and category, partner identity in secure storage.
2. **Screens:** shared switch in the entry form (who paid, split), the
   Shared screen (list, balance, settle up), partner pairing screen.
3. **Transport A:** update file, encryption, share sheet, import.
4. **Transport B:** direct link over Wi-Fi or hotspot.
5. Tests (merge rules, balance, file tampering, wrong key), emulator
   check, SECURITY (T14).

A and B ship separately: A first (0.8.0), B next (0.9.0).

## Answered questions

1. "Shared" is the default category for her items, and the original
   category is shown with each expense.
2. Each of you can delete any shared expense; keeping beats deleting
   when both of you changed it.
