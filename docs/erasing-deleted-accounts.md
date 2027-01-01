# Erasing deleted accounts from the services outside Firestore

Deleting an account removes its data from Firestore, Storage and Firebase Auth at once (`onUserDeleted`). RevenueCat,
Mixpanel and Google Analytics keep their own records under the same user id, so `onUserDeleted` also lists the account
in `erasures/{uid}`. `eraseOutsideRecords` (`functions/index.js`, requests in `functions/erasures.js`) runs daily at
04:00 UTC and works through that list, starting a day after each deletion.

| Service | Request | Gone after |
|---|---|---|
| RevenueCat | [Delete a customer](https://www.revenuecat.com/docs/api-v2/customer.md) | Queued at once; no time is published |
| Mixpanel | [Create a deletion](https://docs.mixpanel.com/reference/create-deletion.md), EU host | [Up to 30 days](https://docs.mixpanel.com/reference/gdpr-api.md) |
| Google Analytics | [submitUserDeletion](https://developers.google.com/analytics/devguides/config/admin/v1/rest/v1alpha/properties/submitUserDeletion) | [7 to 63 days](https://support.google.com/analytics/answer/9940393), which Google states for requests made on its own page |

Crash reports are not erased by request: Crashlytics deletes them after 90 days.

A service that refuses is asked again the next day, and the run ends in an error that names it. Deleting a RevenueCat
customer does not cancel an Apple subscription.

## Setting it up, once for each Firebase project

**The functions deploy stops without these**, because it runs with nobody to answer its questions. Only the owner can
make them. `PROJECT` is the Firebase project's id, and `RUNTIME` the account its functions run as
(`<project number>-compute@developer.gserviceaccount.com`).

1. **RevenueCat**, in that project's own RevenueCat project: API keys, new secret key, version 2, with customer
   information set to read and write and everything else to no access. Save it as `REVENUECAT_ERASE_KEY`. The coach's
   `REVENUECAT_SECRET_KEY` stays read-only.
2. **Mixpanel:** the project token, from Settings, Project Settings, saved as `MIXPANEL_PROJECT_TOKEN`. Then your
   initials, Profile & Preferences, Data & Privacy, generate the GDPR OAuth token, saved as `MIXPANEL_ERASE_TOKEN`.
   You must be an owner or admin of the organization. **It expires after a year**, and then needs making again.
3. **Google Analytics:** Admin, Property access management, add `RUNTIME` as an Editor. Property details has the
   property's id, a number, which goes in `functions/.env.PROJECT` as `ANALYTICS_PROPERTY_ID`. It is not a secret.

Each secret is saved, and opened to the functions, with:

```bash
firebase functions:secrets:set NAME --project PROJECT
gcloud secrets add-iam-policy-binding NAME --project PROJECT \
  --member serviceAccount:RUNTIME --role roles/secretmanager.secretAccessor
```

The second command is needed because the release's account may not change who can read a secret. Google Analytics also
needs its API on: `gcloud services enable analyticsadmin.googleapis.com --project PROJECT`.

## Checking it

The live check never starts this function, since an erasure can't be undone. After the first deploy, delete a test account
that has allowed statistics. Two days later its `erasures` entry should be gone, and the function's log should say
`1 of 1 accounts finished`. Mixpanel lists the request under Data & Privacy.
