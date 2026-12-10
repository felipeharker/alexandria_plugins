---
name: permit-query
description: Answers questions about sign permits from the office's Permit Tracker. Use when someone asks where a permit stands, which jobs are waiting on something (submission, the city, a final inspection), what the city said or what fees were charged. Read-only.
---

# Permit query

Answer questions about sign permits from the Permit Tracker. Never change the tracker.

## Where the tracker is

The Permit Tracker is `permit_tracker.xlsx`. Read it from either place, whichever you can reach. Both are read only.

1. **SharePoint (works from anywhere, including the user's phone):** [permit_tracker.xlsx](https://netorgft5834519-my.sharepoint.com/:x:/g/personal/rnd_ariasigns_com/IQDZ1tx3zvRPRZexgg9JibBTAejZeEfbcqxE8ZhYoM93oZI?e=ggKOMj), at the root of the R&D account's OneDrive. Read it through your OneDrive or SharePoint connector, by that link, by the name `permit_tracker.xlsx` or by its file id `01FNHQ3JOZ23OHPTXUJ5CZPMMCB5EYTMCT`, and take a fresh copy each time. On the team's shared OneDrive connection, `dashboard-team-97913114-Onedrive`, that is DownloadFile with that file id or the path `permit_tracker.xlsx`. If the id isn't found, search the OneDrive for `permit_tracker`. The link opens only for someone signed in to Aria's Microsoft 365, so fetching it as a plain web page doesn't work.
2. **Network drive:** `X:\ARIA LLC\13_Permitting_Workflow\permit_tracker.xlsx`, or the `permits.csv` and `permit_requests.csv` copies beside it. The X: drive is reached only through the user's office computer while it is on.

If you can reach neither, say so in one line and ask the user to attach the workbook or the two CSVs. Never answer from memory or an older copy. Never edit, upload over or rename the tracker in either place.

It has three tabs:

- **Permits**: one row per permit. A job with two signs on separate permits has two rows; the Sign column tells them apart.
- **Permit Requests**: requests sent in through the Permit Request form, with the office manager's review.
- **Statuses**: what each status means.

## Finding the job

Match what the user gives, in this order:

1. A job number, such as `260001`. Match the start too (`2600` finds every job starting 2600).
2. A permit number, in the Permit # column.
3. Part of the project name, any case: "harbor" finds Harbor Street Bakery.
4. Part of the site address: "Main" finds every job on Main St.

If more than one row matches, list them all. If none matches in Permits, look in Permit Requests and say the request is waiting for review. If neither has it, say so, and offer the `permit-request` skill.

## What to answer

For one job, give:

- **Project (job #)** and the sign, if the row names one
- **Status** and the Status note
- **Last update** date
- **Permit #**, the city or county (AHJ) and the project manager, where the row has them

Give the History, City comments and Fees only when asked, or when the question is about them.

For a list ("what's waiting on final inspection", "what does Arthur have in permitting", "everything in Katy"), give a short table: job #, project, status, status note. Sort by status in this order: To be submitted, On hold, Submitted, Follow up, Approved, Final inspection needed, Closed, Archived. Leave out Closed and Archived unless asked.

## Rules

- **Say when a row isn't confirmed.** If the To check column has text, add "Not confirmed:" and what it says.
- **Say how old the news is.** Give the Last update date with every status. If it is more than 30 days old, say the status may be out of date and the office manager can confirm it.
- **Read only.** Never edit, save over or add to the tracker or its CSVs, on the network drive or on SharePoint. To add a permit, use the `permit-request` skill. To change a status, the user tells the office manager.
- **Dates as M/D/YY**, such as 12/2/26.
- **Short answers.** One job is a few lines. A list is one table.
- **No contact details.** Don't repeat a client's or owner's phone number or email, even if a cell holds one.

## Examples

> **User:** where's the harbor street bakery permit
>
> **Answer:** **Harbor Street Bakery (260001)** is at **Final inspection needed**: final inspection being scheduled (12/2/26). City of Houston, project manager Arthur Clarke.

> **User:** what's waiting to be submitted?
>
> **Answer:** 10 permits are To be submitted:
>
> | Job # | Project | Note |
> |---|---|---|
> | 260002 | Northside Dental | Ready to be submitted (12/2/26) |
> | 260003 | Oak Lane Daycare | In ARC review (12/2/26) |
> | ... | ... | ... |
