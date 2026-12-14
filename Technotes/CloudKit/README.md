# Wireloom's iCloud schema

`Wireloom.ckdb` is the complete CloudKit schema for the iCloud account: every record type, field and index the sync code in `Modules/Account/Sources/Account/CloudKit/` uses. The container is `iCloud.io.lionsharetech.apps.Wireloom`.

Write the schema from this file rather than letting the app create it. In the development environment CloudKit creates only the fields a test run happens to fill in, and the production environment rejects any save that uses a field it does not have. A schema created by one test run is therefore incomplete: imports and saves that use the missing fields (a feed's custom name or home page, most article fields) fail in TestFlight and App Store builds.

When the sync code adds or changes a field, update this file in the same change, then import and deploy it again.

## Importing and deploying

On a Mac with Xcode:

1. In the CloudKit Console (icloud.developer.apple.com), make sure the Lionshare Technologies team is selected, open the account menu, then Settings → Tokens & Keys, and create a **CloudKit Management Token**. Copy it.
2. Save the token for `cktool`: `xcrun cktool save-token --type management`, and paste it when asked.
3. Check the file against the development schema (nothing is changed):
   `xcrun cktool validate-schema --team-id <Team ID> --container-id iCloud.io.lionsharetech.apps.Wireloom --environment development --file Technotes/CloudKit/Wireloom.ckdb`
4. Import it into development:
   `xcrun cktool import-schema --team-id <Team ID> --container-id iCloud.io.lionsharetech.apps.Wireloom --environment development --file Technotes/CloudKit/Wireloom.ckdb`
5. In the CloudKit Console, select the container, check the development record types and indexes, then **Deploy Schema Changes** to production.

`xcrun cktool export-schema --team-id <Team ID> --container-id iCloud.io.lionsharetech.apps.Wireloom --environment production` prints what production has now.

Fields can be added to a deployed schema but not removed or changed in type, so check the file before deploying. The file starts from the production schema as deployed on 2026-12-14, including the indexes CloudKit added on its own, and only adds to it: keep it that way, because a deploy may not remove what production already has.

The long string fields that hold article text (`contentHTML`, `contentText`, `summary`) and the compressed text (`contentTextData`) have no indexes: nothing queries them, and indexing large values costs storage.
