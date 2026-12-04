import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const source = readFileSync(join(here, '1794720000_table_catalogs_pdf_template.js'), 'utf8')

class TextField {
  constructor(options) {
    Object.assign(this, options)
  }
}

function loadMigration() {
  const registered = []
  new Function('migrate', 'TextField', source)((up, down) => registered.push({ up, down }), TextField)
  assert.equal(registered.length, 1)
  return registered[0]
}

function fakeApp(initialFieldNames) {
  const fields = new Map(initialFieldNames.map((name) => [name, { name }]))
  const saved = []
  const catalogs = {
    fields: {
      add(field) {
        fields.set(field.name, field)
      },
      removeByName(name) {
        fields.delete(name)
      },
    },
  }
  const app = {
    findCollectionByNameOrId(name) {
      assert.equal(name, 'table_catalogs')
      return catalogs
    },
    save(collection) {
      assert.equal(collection, catalogs)
      saved.push([...fields.keys()])
    },
  }
  return { app, fields, saved }
}

test('Given the pdf template migration, when applied, then a bounded text field is added', () => {
  const { up } = loadMigration()
  const { app, fields, saved } = fakeApp(['title', 'content'])

  up(app)

  const field = fields.get('pdf_template')
  assert.equal(field instanceof TextField, true)
  assert.equal(field.max, 20000)
  assert.deepEqual(saved, [['title', 'content', 'pdf_template']])
})

test('Given the pdf template migration, when reverted, then only the pdf_template field is removed', () => {
  const { down } = loadMigration()
  const { app, fields, saved } = fakeApp(['title', 'content', 'pdf_template'])

  down(app)

  assert.deepEqual([...fields.keys()], ['title', 'content'])
  assert.deepEqual(saved, [['title', 'content']])
})
