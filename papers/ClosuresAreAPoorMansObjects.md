# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

A library accepts a callback. The caller supplies a replacement. What makes the next event reach the replacement? On Bluesky’s web client the scroll-to-top button appeared when the reader scrolled down and stayed on screen when the reader scrolled back up. The library had updated the handler. The browser still reached the first render through a closure.

We follow the update and the event through the application and its library, then run the web listeners with three scroll events. Two repairs work for different reasons. Keeping the first listener defeats one of them. That difference motivates CoD¹’s division of labor. A `here` callback gives a library direct access to a live caller’s bindings. Anything needed after that caller returns needs an explicit home. A CoD¹ counterexample shows precisely what this buys a maintainer. The choice of which state to read becomes visible in a reference assignment. Both choices pass lifetime checking.

## The button that stayed on screen

Consider the [bug Bluesky worked around in November 2023](https://github.com/bluesky-social/social-app/commit/8d7475c13069f99170b40d696a7371c94020ef46). You find [Bluesky’s scroll handler](https://github.com/bluesky-social/social-app/blob/487d871cfd89948f4db9944c4bb414d268a56537/src/lib/hooks/useOnMainScroll.ts#L24-L92). Its rule fits in two lines. Here `shown` stands for `isScrolledDown` and `height` for the window height.

```js
if (!shown && y > height) show()
else if (shown && y < height) hide()
```

Scroll down past one window. The button appears. That establishes that a scroll reached the handler and that the setter worked. Now scroll back to the top. For the second branch to run, the handler must read `shown` as true. **Where does that read go?**

In the very same function, `startDragOffset.value` can change on every web scroll. A handler from the first render can follow that shared object and see the latest offset. The Boolean belongs to a particular render. A new render supplies a new binding and a new handler. Logging the Boolean in the component can show true while logging it in the scroll handler still shows false. Both logs can be accurate.

### Follow the write, then start over at the event

[Bluesky’s lockfile](https://github.com/bluesky-social/social-app/blob/487d871cfd89948f4db9944c4bb414d268a56537/yarn.lock) selects Reanimated 3.4.2. Its [scroll hook](https://github.com/software-mansion/react-native-reanimated/blob/3.4.2/src/reanimated2/hook/useAnimatedScrollHandler.ts#L42-L76) wraps the application’s handlers in a dispatcher called a *worklet*. On a rebuild, [`useEvent`](https://github.com/software-mansion/react-native-reanimated/blob/3.4.2/src/reanimated2/hook/utils.ts#L37-L49) keeps the handler object and calls `updateWorklet`. Inspect its `worklet` field after the update and you will find the new dispatcher. A test of that field would pass.

Start instead at [the component that supplies the web listener](https://github.com/software-mansion/react-native-reanimated/blob/3.4.2/src/createAnimatedComponent.tsx#L709-L720). It reads the entry for the event name. The [constructor](https://github.com/software-mansion/react-native-reanimated/blob/3.4.2/src/reanimated2/WorkletEventHandler.ts#L5-L43) built that entry by passing the original dispatcher to `jsListener`. The returned closure remembers the argument to that call. Assigning to a field on the object leaves the argument alone.

```text
After the button appears

updateWorklet  →  object.worklet             →  dispatcher₁  →  onScroll₁  →  true
next scroll    →  object.listeners.onScroll  →  dispatcher₀  →  onScroll₀  →  false
                   (closure from jsListener)
```

The two paths fork **inside the same object**. The listener keeps a dispatcher, the dispatcher keeps a handler collection, and one handler keeps the first render’s Boolean. All of them are live. The missing operation is the one that would reconnect delivery to the update. [A reduced upstream report](https://github.com/software-mansion/react-native-reanimated/issues/5360) also describes stale captures on the web. We consider only the web path.

### How a library detail became an application convention

[Bluesky introduced a web wrapper](https://github.com/bluesky-social/social-app/blob/8d7475c13069f99170b40d696a7371c94020ef46/src/lib/hooks/useAnimatedScrollHandler_FIXED.web.ts#L4-L44). It used closures again. This time even the oldest forwarding function could reach a shared reference. Once the effect updated `current`, the next call went to the new configuration. The wrapper had to forward five kinds of events, including drag and momentum events.

For a screen author, correctness now depended on **where a familiar hook was imported from**. The library and the wrapper both exported `useAnimatedScrollHandler`. Profile lists and feeds still imported it directly from the library. The [December repair](https://github.com/bluesky-social/social-app/commit/8929ff526fa7f81c23decaf05898f396e5fe0de9) changed those imports and gave the wrapper the conspicuous name `useAnimatedScrollHandler_FIXED`. A reviewer could read every line of the visibility rule and miss the difference between two screens.

[Reanimated’s revised web class](https://github.com/software-mansion/react-native-reanimated/blob/5c7bcd1482bbc5e6ffe4284c616a7e2d26863d2f/src/reanimated2/WorkletEventHandler.ts#L94-L129) takes another route. Each update rebuilds the listeners. A consumer that reads the new entry gets a new closure. What happens to a consumer that kept the old entry? This matters when deciding whether it is safe to cache a listener. Bluesky eventually [removed its wrapper and changed the imports again](https://github.com/bluesky-social/social-app/commit/133bc2921ed9beaafa111afca2404722201f037f).

## A scroll that reveals the fault before the button does

Set the window height to 600 and deliver offsets **700, 600, 100**, completing each update before the next event. At 700 the button should appear. At exactly 600 neither branch should fire. At 100 it should disappear. That middle event gives us a way to observe a wrong read while the display is still right.

[ScrollListener.mjs](examples/ScrollListener.mjs) runs the two library versions’ own `jsListener` and web handler code. It models the application guard, successive renders, the dispatcher, the wrapper’s forwarding and the view’s choice of listener. After each update the script verifies that the object’s `worklet` field holds the new dispatcher. Each digit records hidden (`0`) or visible (`1`). The middle column of results lists only requests actually made.

| Delivery path | Handler reads | Requests | Display after each event |
| --- | --- | --- | --- |
| Original web class | `000` | `1` | `111` |
| Original class, keep the first entry and forward through `current` | `011` | `10` | `110` |
| Revised class, read the entry again | `011` | `10` | `110` |
| Revised class, deliberately keep the first entry | `000` | `1` | `111` |

The last row changes only the consumer. Rebuilding a table cannot replace a function somebody has already taken out of it. Forwarding through a shared reference works even through the first listener. These repairs agree on the screen when the view refreshes its listener, yet give different answers to the maintainer’s caching question.

<details>
<summary>Reproduce the four rows from the repository root</summary>

We used Node.js 26.15.1 and the GitHub CLI. The script checks both source files against their SHA-256 digests before loading the relevant lines, strips TypeScript types and selects the web path. It runs without a browser, React scheduling or native registration. The last row is a deliberate counterexample. We make no claim that the revised component caches the first listener.

```sh
dir=$(mktemp -d)
old=6badd355d49b65efe70c39da29e27e54c8456bc7
new=5c7bcd1482bbc5e6ffe4284c616a7e2d26863d2f
for rev in "$old" "$new"
do
    gh api -H 'Accept: application/vnd.github.raw+json' \
        "repos/software-mansion/react-native-reanimated/contents/src/reanimated2/WorkletEventHandler.ts?ref=$rev" > "$dir/$rev.ts"
done
node papers/examples/ScrollListener.mjs "$dir/$old.ts" "$dir/$new.ts"
```

</details>

## Which call has to stay alive?

Should a CoD¹ port make the browser take a `here` callback? The first scroll may arrive long after registration returns. A `here` parameter would give the browser no right to keep the body that long. A registration needs a lasting reference to the view and a way to deliver an event to it. **Inside one delivery**, however, the situation reverses. The visibility rule can ask the caller to show or hide the button and finish before that caller returns. Why allocate a second object just to let the rule make that request?

[ScrollButton.cod](examples/ScrollButton.cod) models a view with two frames, one hidden and one visible. The view owns both. Its `current` reference selects the displayed frame. Each delivery gets a fresh `request` body that can update the view directly. The trace records reads, requests and the displayed state.

```cod
proc deliver(here request(visible:bool) -> void, frame:const Frame in G, y:UInt64)
    -> void ∀[const owner G] {
    trace(10, frame.visible)
    if (!frame.visible && y > @height) { request(true) }
    else if (frame.visible && y < @height) { request(false) }
}
```

The replay starts with `selected` referring to the first frame. Here is the caller’s loop body. The library supplies the offsets synchronously so that we can run both choices on the same input.

```cod
offsets() (y) => {{
    if (!keep_first) { (selected = screen.current):void }
    deliver(selected, y) (visible) => {{
        trace(20, visible)
        if (visible) { (screen.current = shown):void }
        else { (screen.current = first):void }
    }}
    trace(30, screen.current.visible)
}}
```

Run the program from the repository root. The development booter accepted both paths. The tens digit identifies a read (`1`), a request (`2`) or the display (`3`). The units digit gives the Boolean.

```sh
cod-booter --check-declarations papers/examples/ScrollButton.cod
cod-booter --run papers/examples/ScrollButton.cod
```

| State selected at delivery | 700 | 600 | 100 |
| --- | --- | --- | --- |
| Keep the first frame | `10 21 31` | `10 31` | `10 31` |
| Read `screen.current` | `10 21 31` | `11 31` | `11 20 30` |

At 600 we can point to the fault before the missing hide request. In the first row, `selected.visible` is false and `screen.current.visible` is true. The read and write use different references. Rebinding `selected` on entry repairs the discrepancy. Both branches already supply a fresh request body on every event.

### Is this a closure?

A [closure](https://github.com/e-wrks/cod-lang/blob/main/docs/Glossary.md#closure) pairs code with bindings from its defining environment. How does `deliver` change the caller’s view without knowing where the caller keeps it? **`here` is CoD¹’s solution to that closure problem.** The body can use `screen`, `shown` and `first` directly. A library can forward the body through a compatible `here` parameter. It cannot store a closure value for the next event. [Direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access)

Which caller matters if the library forwards the request? In the [forwarding experiment](examples/FareChecks.md#which-call-has-to-stay-alive), a relay retires before a scanner calls a body twice. The body still adds 80 and 95 to the same local slot in its supplier. Moving the retirement up one call would destroy that slot before the first addition. The booter rejects the transfer. It also rejects a variant that drops the read, so the diagnostic alone cannot establish which dependencies it distinguished.

Each call requires the original supplying invocation, the slots and owners the body uses, and its control destinations to remain live. Preserving a slot alone would leave a nonlocal `return` with nowhere to go once its supplier had returned. Changing a synchronous helper to queue the same body for use after its supplier returns would therefore require a new interface. That is the point at which the caller must decide what survives. [Cleanup and return controls](examples/FareChecks.md#move-one-word-up-the-call-chain) · [Callable selection and storage](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage)

## Where OOP, OsOP and COP meet

Suppose a maintainer sees the button at offset 100. Is the listener stale, did the rule change, or is the window shorter than expected? Append `visit(50)` after `visit(100)` in `offsets`. We ran each change separately. The last two rows use `replay(false)` so that each delivery reads the current frame.

| Change to the working program | At 100 | At 50 |
| --- | --- | --- |
| Keep the first frame with `replay(true)` | `10 31` | `10 31` |
| Delete the `else if` branch in `deliver` | `11 31` | `11 31` |
| Install `@height <- 90` | `11 31` | `11 20 30` |

At 100 the read alone singles out the stale frame. The other two cases agree even on that read. Scrolling to 50 crosses the shorter window’s threshold and separates them. Every case calls for a different maintenance decision. Where should each decision live?

### OOP encapsulates the state that survives

When the display changes, who may publish the next frame? A view can keep `current` private and offer an operation that always starts from it. Subscribers can keep the view. Letting each subscriber keep a frame instead makes every subscriber responsible for tracking replacements. **Object-Oriented Programming (OOP)** puts that responsibility with the object that controls publication. The experiment deliberately exposes both references so that we can make the mistake.

The original library already had a class. Its update method changed one field while an outgoing closure kept a second path to the old dispatcher. To review an encapsulation boundary, follow what clients can keep after the method returns. A private field alone says little about that.

### OsOP expresses the behavior of the participants

Should a button hide at exactly one window height? A view knows which frame it displays. An event source knows the offset. Neither author should have to change their component to let a different screen choose another rule. **Objects-Oriented Programming (OsOP)** gives the author of the joint behavior a place to define how those participants work together. A `knowhow` names the operation and a selected implementation supplies its rule. The missing hide branch belongs there. Refreshing a stale reference cannot restore it.

### COP connects the operation to this invocation

Two windows can use the same visibility rule at different heights. Capturing the height at registration would make a resize another reason to rebuild listeners. **Capability-Oriented Programming (COP)** lets a reusable action state which effects it may require, while the caller supplies the environment for this delivery. A nominal cap bounds those requirements. An active installation answers the request. An author can change the height for one call without changing which frame the view owns or how equality works.

The replay uses a plain procedure for the rule and an installed `@height` for the window. The browser subscription and generic interface above are design sketches. The [separate composition experiment](examples/FareChecks.md#three-ways-to-get-203) exercises `knowhow` and cap composition. One stored adjustment applied twice gives the same price as a doubled adjustment applied once. Tracing the inputs tells them apart. Changing the active fee changes the result without rebuilding either calculation. [OsOP & COP](OsOP.md#what-survives-in-the-regular-compiler)

## Why leave closure values out?

Bluesky’s own repair is a strong objection to the title. A closure over a shared reference works. A language with escaping closures can also give a synchronous parameter a nonescaping contract. Why give up the convenience of packaging a handler and its environment in one expression?

Consider reviewing a change that caches a listener. In the original program the reviewer must follow successive closures across library and application code to discover whether the listener keeps a render or a route to the latest render. The signature accepts the same scroll event either way. In CoD¹ the reviewer can dismiss every `here` argument as a candidate for storage. For the part that does persist, the same questions apply as for the rest of the view’s objects. Which reference did the subscriber keep? Who owns its target? Which operation replaces it? The [CoD¹ design](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction) spends extra declarations and construction code to keep those questions in one object model.

A reference to an old frame can be exactly right for a screenshot. A live button needs the current frame. The distinction belongs to the application, and an opaque object can hide it just as effectively as a closure. The [tariff correction experiment](examples/FareChecks.md#the-next-caller-really-does-arrive-tomorrow) makes both promises to different clients at once.

## The converse belongs to CoD²

The [CoD charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#2-领域语义是一等对象) takes both sides of the [old exchange about objects and closures](https://people.csail.mit.edu/gregs/ll1-discuss-archive-html/msg03277.html) seriously. [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks which of these implementation decisions a domain author should have to make.

## Conclusion

The update succeeded and the next event missed it. Tracing the listener explains both observations and predicts which repair survives a cached listener. The follow-up changes to Bluesky’s imports show how far the library’s choice reached into application maintenance.

CoD¹ rules out keeping the caller’s `here` body after its supplier returns. It still accepts both frame selections. Under sequential delivery with completed updates, the first wrong read precedes the first wrong display by one event. The replay leaves scheduling, concurrent updates and browser integration open.

We have evidence of maintenance work in one application. Whether CoD¹ reduces that work remains an empirical question. Give maintainers both a live view and a frozen preview, then ask them to cache the listener without breaking either. Measure the time to a correct change and record which modules they had to inspect. A repair that silently turns the preview into a live view fails even if the button disappears on cue.
