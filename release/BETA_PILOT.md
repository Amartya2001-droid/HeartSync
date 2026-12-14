# Shared-device pilot: 5–10 consenting pairs

This is a plan, not completed testing. Recruit only once a signed test build and
approved support/privacy routes exist. Each person opts in separately and can skip
any part. Use fictional responses for the first walkthrough. Do not collect notes,
screenshots, backups, contact details or ratings in the checklist. Store any
recruiting contact list separately from the random pair code. Do not publish
results for a tiny cohort if an individual or pair could be identified.

## Measure the core loop before adding billing

1. Watch both perspectives get saved on one device, without prompting. Mark
   whether both people finished unassisted. Ask whether each understood that the
   other person can see saved responses on this device.
2. Follow up on or after day 7. Ask whether the pair completed another check-in
   on days 1–7 without the facilitator. Log one yes/no answer per pair. A
   partial or missed follow-up stays missing; do not count it as a negative.
3. Show a description of one optional themed conversation pack. Ask if they
   would try it. Log only yes/no or leave it blank. If paid demand matters, test
   willingness at a stated price separately. Do not charge during this pilot.

An example header with **no participant rows**:

```csv
pair_code,first_session,first_completed_unassisted,followup_day,returned,pack_interest
```

Use a random unused code from B001–B999. Save the checklist outside the Git
checkout, then run:

```sh
python3 scripts/beta_summary.py /private/path/heart-beta-cohort.csv --as-of YYYY-MM-DD
```

Dates use YYYY-MM-DD. Answers use yes/no; an unasked pack question is blank.
The command reports cohort counts, not analytics, purchases or a product-market
fit result. Delete the private checklist after completing the pilot review.
