// Entry point: signed-out visits to /#/[id] go to the static list page when one exists,
// so anonymous readers never start the live app. Everything else loads main.js.
import { getInitAuth } from './packages/app-toolkit/js/pocketbase-auth.js'

const initAuth = getInitAuth()
const signedIn = Boolean(initAuth.authToken && initAuth.authModel)
const hashListId = (location.hash.match(/^#\/([a-z0-9]+)$/) || [])[1]

async function boot() {
  if (!signedIn && hashListId && location.pathname === '/') {
    const response = await fetch(`/lists/${hashListId}/list.json`, { method: 'HEAD' }).catch(() => null)
    if (response?.ok) {
      location.replace(`/lists/${hashListId}/`)
      return
    }
  }
  await import('./main.js')
}

boot()
