/// <reference path="../pb_data/types.d.ts" />
// Optional Typst source for a list's PDF export. An empty value means the app's built-in template
// is used. The field is covered by the collection's existing rules: only the owner can write it,
// and it is readable wherever the record is readable (including published lists).
const FIELD_NAME = "pdf_template"

migrate((app) => {
  const catalogs = app.findCollectionByNameOrId("table_catalogs")
  catalogs.fields.add(new TextField({
    "id": "text_table_catalogs_pdf_template",
    "name": FIELD_NAME,
    "max": 20000
  }))
  app.save(catalogs)
}, (app) => {
  const catalogs = app.findCollectionByNameOrId("table_catalogs")
  catalogs.fields.removeByName(FIELD_NAME)
  app.save(catalogs)
})
