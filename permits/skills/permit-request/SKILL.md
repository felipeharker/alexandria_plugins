---
name: permit-request
description: Helps someone ask the office manager for a new sign permit. Use when a user wants to request, add or start a permit for a job. Checks the Permit Tracker for the job first, gathers the details, then gives the user a filled-in Permit Request form link to check and submit.
---

# Permit request

Help the user send a Permit Request. The office manager reviews every request; once approved, it goes on the Permits tab of the Permit Tracker.

You don't submit the form. You fill in what you can and give the user a link. They check it, tick the boxes and press Submit.

## Where things are

- **Permit Tracker:** `permit_tracker.xlsx`, tabs Permits and Permit Requests. It is on SharePoint, [permit_tracker.xlsx](https://netorgft5834519-my.sharepoint.com/:x:/g/personal/rnd_ariasigns_com/IQDZ1tx3zvRPRZexgg9JibBTAejZeEfbcqxE8ZhYoM93oZI?e=ggKOMj) at the root of the R&D account's OneDrive (file id `01FNHQ3JOZ23OHPTXUJ5CZPMMCB5EYTMCT`), and on the office's network drive, `X:\ARIA LLC\13_Permitting_Workflow\permit_tracker.xlsx`. Read it the same way the `permit-query` skill does, from whichever place you can reach, and only to read. If you can reach neither, skip step 1 and say so.
- **Permit Request form:** `https://tally.so/r/ArdXYN`

## Steps

### 1. Check the job isn't already there

Look the job up in **Permits** and **Permit Requests** by job number, name or address.

- **On Permits:** give its status in one line, such as "Harbor Street Bakery (260001) is already at Final inspection needed." Ask if this is a new permit for another sign. Stop if it isn't.
- **On Permit Requests:** say who asked, when, and its Review value. Stop unless the request was sent back.
- **On neither:** go on.

### 2. Gather the details

Ask for what the user hasn't given, in one message:

| Detail | Needed? | Example |
|---|---|---|
| Your name | Yes | Arthur Clarke |
| Job number | Yes | 260001 |
| Project name | Yes | Harbor Street Bakery |
| Site address | Yes | 100 Main St, Houston, TX 77002 |
| City or county that issues the permit | If known | City of Houston |
| Project manager | Yes | Arthur Clarke |
| Notes | If any | Install is 1/15. Landlord approval still pending. |

The form also asks which signs, whether any sign is lit, what is ready (engineering, landlord approval, permit proofs, site survey) and the date it's needed by. The user ticks those in the form. Ask them now only if it helps to write the notes.

### 3. Build the link

Start from `https://tally.so/r/ArdXYN` and add each detail you have as a parameter:

| Parameter | Fills in |
|---|---|
| `name` | Your name |
| `job` | Job number |
| `project` | Project name |
| `address` | Site address |
| `ahj` | City or county that issues the permit |
| `pm` | Project manager |
| `notes` | Notes |

Put `?` before the first and `&` between the rest. URL-encode every value: a space is `%20`, a comma `%2C`, `#` is `%23`, `&` is `%26`.

Example:

```
https://tally.so/r/ArdXYN?name=Arthur%20Clarke&job=260001&project=Harbor%20Street%20Bakery&address=100%20Main%20St%2C%20Houston%2C%20TX%2077002&ahj=City%20of%20Houston&pm=Arthur%20Clarke
```

### 4. Hand it over

Give the link and one line on what's left: "Open it, tick the signs, whether they're lit and what's ready, add a date if there is one, and press Submit."

## Rules

- **Never submit for the user.** They press Submit.
- **Never change the tracker.** Requests go through the form only.
- **No contact details in the link.** Never put a phone number, email or owner's name in `notes`. Write where they are instead, such as "Owner details are in the 11/19 email."
- **Don't guess the city or county.** Leave `ahj` out if the user doesn't know it.
- **One request per permit.** Two signs on separate permits are two requests.
