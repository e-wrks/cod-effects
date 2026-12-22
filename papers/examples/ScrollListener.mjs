// Run with the two original WorkletEventHandler.ts files described in the paper.
// Only the web listener and its container are needed. The view and renders are a model.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'

function source(path, expected) {
  const bytes = readFileSync(path)
  assert.equal(createHash('sha256').update(bytes).digest('hex'), expected, path)
  return bytes.toString().split('\n')
}

async function webClass(parts) {
  const js = stripTypeScriptTypes(parts.join('\n'))
  const module = await import('data:text/javascript;base64,' + Buffer.from(js).toString('base64'))
  return module.default
}

const old = source(process.argv[2], 'd1530c63e97d002e7d03aeb51921ebf2f6cb4bcfd9c5142f7994c780d440040d')
const revised = source(process.argv[3], '303b6ac63262f62659d42b32d691d4a1d8fe03f6303478e8bed19ae158d2cd7c')
const Original = await webClass([
  'const NativeReanimatedModule = {native: false}',
  ...old.slice(4, 65),
])
const Rebuilt = await webClass([
  ...revised.slice(17, 25),
  ...revised.slice(93, 138),
  'export default WorkletEventHandlerWeb',
])

function run(Handler, proxy, retainFirst = false) {
  let visible = false
  const reads = [], writes = [], display = []
  const names = ['onScroll']
  // Each render supplies a new binding. Complete each update before the next event.
  function render(shown) {
    function onScroll({y}) {
      reads.push(Number(shown))
      if ((!shown && y > 600) || (shown && y < 600)) {
        visible = !shown
        writes.push(Number(visible))
      }
    }
    return {onScroll}
  }
  let current = render(visible)
  function dispatcher(handlers) {
    return event => handlers.onScroll(event)
  }
  function worklet() {
    return dispatcher(proxy ? {onScroll: e => current.onScroll(e)} : current)
  }
  const handler = new Handler(worklet(), names)
  const first = handler.listeners.onScroll
  for (const y of [700, 600, 100]) {
    const before = visible
    const deliver = retainFirst ? first : handler.listeners.onScroll
    deliver({nativeEvent: {y}})
    display.push(Number(visible))
    if (visible === before) continue
    current = render(visible)
    const next = worklet()
    if (Handler === Rebuilt) handler.updateEventHandler(next, names)
    else handler.updateWorklet(next)
    assert.equal(handler.worklet, next)
  }
  return [reads, writes, display].map(xs => xs.join('')).join(' ')
}

for (const [label, actual, expected] of [
  ['original', run(Original, false), '000 1 111'],
  ['forward through current', run(Original, true, true), '011 10 110'],
  ['rebuild and reread', run(Rebuilt, false), '011 10 110'],
  ['rebuild but keep first', run(Rebuilt, false, true), '000 1 111'],
]) {
  console.log(label, actual)
  assert.equal(actual, expected)
}
