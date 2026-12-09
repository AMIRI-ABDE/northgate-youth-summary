# Northgate Youth Mentoring: youth summary on Nonprofit Cloud

Interview case for Atlas Devshop. This is a slice of a Salesforce Nonprofit Cloud (Agentforce Nonprofit) implementation for a youth mentoring nonprofit with two programs: One-to-One Mentoring and Saturday Study Hall.

The case documents (scope of work, kickoff notes) and the client's data are deliberately **not** in this repository, as the case requires.

## What is in here

| Path | What it is |
| --- | --- |
| `force-app/main/default/lwc/youthSummary/` | **Youth summary**: a read-only Lightning Web Component for the person account record page. It shows the household and guardians, enrollments in both programs, the current mentor and recent meetings (with a warning after 21 days without a meeting), and Study Hall attendance this term. |
| `force-app/main/default/classes/YouthSummaryController.cls` | Apex behind the component: `getSummary(accountId)`, `with sharing`, every query `WITH USER_MODE`. All rules are computed here; the component only displays the result. |
| `force-app/main/default/classes/YouthSummary.cls` | The data returned to the component, one inner class per panel. |
| `force-app/main/default/classes/YouthSummaryControllerTest.cls`, `TestDataFactory.cls` | Apex tests covering every state of every panel. |
| `force-app/main/default/lwc/youthSummary/__tests__/` | Jest tests for the component. |
| `force-app/main/default/objects/Contact/fields/` | Background check status and cleared-on date (volunteer screening), and a staff-only referral source. |
| `force-app/main/default/objects/School_Term__mdt/`, `customMetadata/` | School terms, used to compute "this term" for Study Hall attendance. |
| `force-app/main/default/permissionsets/Northgate_Staff.permissionset-meta.xml` | Staff access: read on the program and people objects, edit on the three custom fields, access to the controller. |

The two programs, their benefits and the Study Hall schedule are standard Program Management records, configured in the org's UI rather than as metadata.

## Data model in one paragraph

Every person (youth, guardian, mentor) is a Person Account. A household is a business account with a household group. Membership is an `AccountContactRelation` with the role Guardian or Youth. Family relationships and mentor matches both live on `ContactContactRelation`, so a mentor is only ever read from the forward `Mentor-Mentee` relationship role, never from the object alone. Enrollments are `ProgramEnrollment`. Meetings and attendance are `BenefitDisbursement` records, with Study Hall walk-ins counted on one anonymous enrollment.

## Privacy

The component never queries or shows birthdate, referral source or meeting descriptions. The Saturday front desk is staffed by teenage volunteers. A test asserts that the serialized summary contains neither.

## Deploy and test

```
sf project deploy start --source-dir force-app --target-org <alias>
sf apex run test --class-names YouthSummaryControllerTest --code-coverage --result-format human --wait 10 --target-org <alias>
npm install
npm run test:unit
```

Then add the **Youth Summary** component to the Account record page in the Lightning App Builder, with the visibility filter `Is Person Account = True`, and assign the `Northgate_Staff` permission set.

## Not built

The optional match rule (refusing a mentor match when the mentor is not eligible) is designed but not built: a complete, tested youth summary came first.
