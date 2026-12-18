# How much of a composition can the caller run now?

A call can return another ready action. Can the caller stop there, keep that selection and compose it again? The test below makes two choices. The first chooses a market's pricing policy. That policy later chooses a unit price. Only the quote reads the quantity.

**The two plans disagree under identical supplies.** At market 1, tier 0 and ten units, the live plan selects the away policy and gives 751. The saved plan selected the home policy earlier and gives 1151. Both include a fee of one. Both use the current tier and quantity.

This is an installed control for [action composition](https://github.com/e-wrks/cod-lang/blob/fe912ae5da3e7f673ce339c711ae7548eb3b2cf9/docs/Glossary.md#action-composition) and [the question about a returned action](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7830831219). It uses the [1259b0c library](https://github.com/e-wrks/cod-seed/blob/1259b0c55853a4838c57dacbc60ad5883f509dd4/booter/library/monad/__modu__.cod#L70-L83) and the earlier `where` and `from` syntax. The proposed `with M` contract and an arbitrary number of nested results remain open.

## Reading the trace

The first two markers delimit preparation and selection. Each later row ends in an actual answer. The program prints one number per line.

| What the caller does | Observed trace | What ran |
| --- | --- | --- |
| Prepare both policies and the live plan | `1` | No application action |
| Select home once and compose the selected policy with the fee | `9 2` | Read market only |
| Order ten standard units on the saved plan | `10 115 40 1151` | Read tier, quote 115, add fee |
| Order two special units on the saved plan | `10 75 40 151` | Same market, new tier and quantity |
| Call the live plan under away supplies | `9 10 75 40 751` | Read the market again |
| Call the saved plan under the same supplies | `10 115 40 1151` | Keep home |
| Call the live plan after restoration | `9 10 115 40 1151` | Read home again |

The first application of `>>=` in prepare yields an action whose invocation selects a quote. `join` constructs a ready action that will call the selector and then its selected quote. The outer policy repeats the same pattern. Calling `chooseMarket()` separately stops after the outer selection. Replacing it with an implicit call of the inner action would need supplies that do not exist yet.

## Complete installed input

Save the following block as `__main__.cod` and run `cod-booter --run __main__.cod` with the matching library. The checked booter also accepted declaration checking and provider emission.

```cod
# Two choices, one order. This source uses the installed 1259b0c syntax.
using "monad" { (>>=), join };
using symbol "std:io" @print;
val symbol @market:UInt64;
val symbol @tier:UInt64;
val symbol @units:UInt64;
region Shop {}

# A quote reads the quantity only on invocation. Print the selected unit price.
data Quote { price:UInt64 }
const proc Quote.(())() -> UInt64 from (@units, @print) {
    behave @print(self.price);
    return self.price * @units
}

data ReadTier {}
const proc ReadTier.(())() -> UInt64 from (@tier, @print) {
    behave @print(10:UInt64);
    return @tier
}

# First choose a quote. Returning it does not run it.
data Rates[owner G] {
    action standard:[-> UInt64] from (@units, @print) in G,
    action special:[-> UInt64] from (@units, @print) in G,
}
proc (const Rates in G).(())(code:UInt64)
    -> action[-> UInt64] from (@units, @print) in G where [const owner G] {
    if (code == 0:UInt64) { return self.standard }
    return self.special
}

proc prepare(source:const ReadTier in G, rates:const Rates in G)
    -> action[-> UInt64] from (@tier, @print, @units) in G where [owner G] {
    action chooseQuote = source >>= rates;
    return join(chooseQuote)
}

data ReadMarket {}
const proc ReadMarket.(())() -> UInt64 from (@market, @print) {
    behave @print(9:UInt64);
    return @market
}

# Each entry is itself a previously composed computation.
data Catalog[owner G] {
    action home:[-> UInt64] from (@tier, @print, @units) in G,
    action away:[-> UInt64] from (@tier, @print, @units) in G,
}
proc (const Catalog in G).(())(code:UInt64)
    -> action[-> UInt64] from (@tier, @print, @units) in G where [const owner G] {
    if (code == 0:UInt64) { return self.home }
    return self.away
}

data AddFee {}
const proc AddFee.(())(subtotal:UInt64) -> UInt64 from (@print) {
    behave @print(40:UInt64);
    return subtotal + 1:UInt64
}

proc order(action work:[-> UInt64] from (@tier, @print, @units) in G,
           code:UInt64, count:UInt64) -> UInt64 where [const owner G] {
    effect @tier <- code;
    effect @units <- count;
    return work()
}

proc demo() -> void {
    own region g:Shop <- make region {};
    const ref premium = make Quote in g { price <- 115:UInt64 };
    const ref basic = make Quote in g { price <- 75:UInt64 };
    action high:[-> UInt64] from (@units, @print) in g = premium;
    action low:[-> UInt64] from (@units, @print) in g = basic;
    const ref source = make ReadTier in g {};
    const ref localRates = make Rates in g { standard = high; special = low };
    const ref otherRates = make Rates in g { standard = low; special = high };
    action home = prepare(source, localRates);
    action away = prepare(source, otherRates);
    const ref catalog = make Catalog in g { home = home; away = away };
    const ref route = make ReadMarket in g {};
    const ref fee = make AddFee in g {};

    # Keep the entire plan ready. No market, tier or quantity is installed.
    action chooseMarket = route >>= catalog;
    action live = join(chooseMarket) >>= fee;
    behave @print(1:UInt64);

    # Execute just the outer choice, then compose again.
    effect @market <- 0:UInt64;
    action chosen = chooseMarket();
    action saved = chosen >>= fee;
    behave @print(2:UInt64);

    # The saved plan still reads the tier and quantity on each order.
    behave @print(order(saved, 0:UInt64, 10:UInt64));
    behave @print(order(saved, 1:UInt64, 2:UInt64));

    # Identical supplies. Only the live plan asks for the market again.
    {{
        effect @market <- 1:UInt64;
        effect @tier <- 0:UInt64;
        effect @units <- 10:UInt64;
        behave @print(live());
        behave @print(saved())
    }};

    # The market is home again. The same live plan observes restoration.
    effect @tier <- 0:UInt64;
    effect @units <- 10:UInt64;
    behave @print(live())
}
demo();
```

## What else did the comparison test?

* End the program after marker 1, then after marker 2. The traces are `1` and `1 9 2`. Omitting the market in the second case rejects. Separately remove the tier or the quantity installation in `order`. Each rejects. Both checking modes leave no provider for these failures.
* Vary both market codes independently. With either market and either tier, equal codes select 115, different codes select 75. Updating premium.price to 119 after selection makes the corresponding saved answer 1191. The selected action keeps a live receiver.
* Move the outer choice to a helper that makes its own `route >>= catalog`, installs the market only inside the helper and returns the selected action. Use the result after the helper returns, without installing another market. The two orders give 1151 and 151 for home, 751 and 231 for away. The helper builds an additional selector. All retained receivers are in the caller's live g.
* Replace the two calls of prepare with `join(source >>= localRates)` and `join(source >>= otherRates)` at the two action bindings. The installed checker stops at construction of Catalog. The working version uses the written result on prepare.

## Can a complete run conceal a difference?

Exchange `@market` and `@tier` in the definitions between `region Shop {}` and `proc demo()`. Keep the client and the symbol declarations unchanged. For both quantities 2 and 10, all four market and tier pairs give the same complete live traces in the two versions. The calculation depends on whether the two codes agree. The order in which it reads them becomes visible when the caller stops after one choice.

| Caller | Original | Exchanged |
| --- | --- | --- |
| Select with only market supplied | Succeeds | Needs tier |
| Select with only tier supplied | Needs market | Succeeds |
| Select with both codes zero, then run live and saved under market 1, tier 0 and ten units | 751 and 1151 | 751 and 751 |

The [42-case comparison](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7831374013) also checked all subsets of the three later supplies after the helper's own installation expired. The two versions require the same symbols overall. A client that can stop early needs to know which call requires each one.

## What did the private compiler preserve?

The [two corrected profiles](https://github.com/e-wrks/cod-seed/tree/b669a296ae40627807b2d5874db64d4e467e5e72/workloads/level-3/nested-forwarding#where-requirements-belong) passed the selector through one, two and eight identity calls. Two returns added 80 bytes of client object text. All four relay counts including zero used the same 16 regional requests totaling 323 bytes. The earlier inferred compiler admitted 12 missing supplies in the 42 cases. The corrected checker preserved the later demand after the helper returned. Even when both layers request the same symbol, the first call's expired installation cannot supply the second.

Forwarding a selector more times does not add another invocation layer. The [next caller](ThreeStops.md) wants to save a market or a particular quote and still price the order later.

## Which forwarding step is missing?

Add these helpers before demo. Stop after marker 1 and print `ignore(chooseMarket)`. It prints 7 without reading a market, tier or quantity. Change only that expression to `ignore(keep(chooseMarket))`. The checked booter stops at the application of keep with a generic instantiation limit. No provider is emitted.

```cod
proc ignore(action plan:[-> action[-> A] throwing X from F in G] throwing Y from H in G)
    -> UInt64 where [A, X, Y, F, H, const owner G] {
    return 7:UInt64
}

proc keep(action plan:[-> action[-> A] throwing X from F in G] throwing Y from H in G)
    -> action[-> action[-> A] throwing X from F in G] throwing Y from H in G where [A, X, Y, F, H, const owner G] {
    return plan
}
```

The same nested input is accepted when ignored. The next test is whether the entire contract survives the return, with the two sets of incoming symbols, both checked departure sets and the one receiver owner still in their original positions. An implementation can check the return without requiring an invocation. A later explicit call must still account for the demands of the stage it enters.
