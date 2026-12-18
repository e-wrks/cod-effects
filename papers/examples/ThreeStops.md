# Can the caller keep just the quote?

[Two invocation layers](DeferredChoices.md) let a client choose a market early and leave pricing for later. Now the client may want to commit to a particular quote while leaving the quantity open. This distinguishes three uses of the same catalog.

| What was selected earlier? | Work still to do | Total at ten units |
| --- | --- | ---: |
| Nothing | Choose away, choose its special rate of 55, price, add one | 551 |
| Home market | Choose home's current special rate of 75, price, add one | 751 |
| Home's standard quote | Read the selected receiver's updated price of 119, price, add one | 1191 |

All three orders see the same final supplies. The last order keeps the quote's identity. The price was 115 when the client selected it. Saving that number instead would give 1151.

[An order built in a loop](BundledOrders.md) increases the depth of the receiver graph while keeping the public price contract fixed. A single invocation runs the nested calculations. Here the caller can also stop between selections and keep an intermediate action.

## Running control

This complete input runs with the installed 1259b0c checked booter and its [monad library](https://github.com/e-wrks/cod-seed/blob/1259b0c55853a4838c57dacbc60ad5883f509dd4/booter/library/monad/__modu__.cod#L70-L83). It uses the earlier declaration and effect lists. Save it as `__main__.cod` and run `cod-booter --run __main__.cod`.

The control has one deliberate duplication. The live computation uses Catalog. To stop twice, the client also knows the concrete rates and chooses one with an explicit branch. The generic [forwarding trial](https://github.com/e-wrks/cod-seed/tree/b669a296ae40627807b2d5874db64d4e467e5e72/workloads/level-3/nested-forwarding#costs-and-boundaries) passes a selector through eight identity calls. It still has only two invocation layers.

```cod
# Keep a market, keep a quote, or choose both on demand.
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

proc demo() -> void {
    own region g:Shop <- make region {};
    const ref premium = make Quote in g { price <- 115:UInt64 };
    const ref basic = make Quote in g { price <- 75:UInt64 };
    action high:[-> UInt64] from (@units, @print) in g = premium;
    action low:[-> UInt64] from (@units, @print) in g = basic;
    const ref discount = make Quote in g { price <- 55:UInt64 };
    action reduced:[-> UInt64] from (@units, @print) in g = discount;
    const ref source = make ReadTier in g {};
    const ref localRates = make Rates in g { standard = high; special = low };
    const ref otherRates = make Rates in g { standard = low; special = reduced };
    action home = prepare(source, localRates);
    action away = prepare(source, otherRates);
    const ref catalog = make Catalog in g { home = home; away = away };
    const ref route = make ReadMarket in g {};
    const ref fee = make AddFee in g {};

    action chooseMarket = route >>= catalog;
    action live = join(chooseMarket) >>= fee;
    behave @print(1:UInt64);
    effect @market <- 0:UInt64;
    action readMarket:[-> UInt64] from (@market, @print) in g = route;
    val code <- readMarket();
    const ref picked = if (code == 0:UInt64) { localRates } else { otherRates };
    action chooseQuote = source >>= picked;
    action fixedMarket = join(chooseQuote) >>= fee;
    behave @print(2:UInt64);
    effect @tier <- 0:UInt64;
    action chosen = chooseQuote();
    action fixedQuote = chosen >>= fee;
    behave @print(3:UInt64);
    premium.price <- 119:UInt64;
    {{
        effect @market <- 1:UInt64;
        effect @tier <- 1:UInt64;
        effect @units <- 10:UInt64;
        behave @print(live());
        behave @print(fixedMarket());
        behave @print(fixedQuote())
    }}
}
demo();
```

The trace starts with `1 9 2 10 3`. Before marker 1 no application action runs. The market reader prints 9 before marker 2. The tier reader prints 10 before marker 3. No quantity has been supplied. The remaining visits and answers are `9 10 55 40 551`, `10 75 40 751` and `119 40 1191`.

## A change the duplicate branch misses

For this comparison set the final market code to zero. Write `catalog.home = catalog.away` before the first market selection, then in a separate run just after it. The control gives **551, 751, 1191** in both cases. Only the live path consulted the edited catalog.

When replacement precedes selection, manually changing the branch to select otherRates too gives **551, 551, 751**. These are the intended answers for that order. A replacement after selection should leave the earlier choice intact. Similarly, rebinding `localRates.standard = localRates.special` before selecting the quote gives 751 on the final call. Rebinding it just after selection keeps 1191.

## A single catalog for all three paths

The following experimental edit gives the catalog one more level of action result. Each entry selects a quote. Calling chooseMarket delivers the selector, calling chooseQuote delivers the quote, and only calling that quote needs units. The two explicit applications of join expose a fully deferred alternative.

```diff
--- __main__.cod
+++ Nested.cod
@@ -32,8 +32,2 @@

-proc prepare(source:const ReadTier in G, rates:const Rates in G)
-    -> action[-> UInt64] from (@tier, @print, @units) in G where [owner G] {
-    action chooseQuote = source >>= rates;
-    return join(chooseQuote)
-}
-
 data ReadMarket {}
@@ -46,7 +40,7 @@
 data Catalog[owner G] {
-    action home:[-> UInt64] from (@tier, @print, @units) in G,
-    action away:[-> UInt64] from (@tier, @print, @units) in G,
+    action home:[-> action[-> UInt64] from (@units, @print) in G] from (@tier, @print) in G,
+    action away:[-> action[-> UInt64] from (@units, @print) in G] from (@tier, @print) in G,
 }
 proc (const Catalog in G).(())(code:UInt64)
-    -> action[-> UInt64] from (@tier, @print, @units) in G where [const owner G] {
+    -> action[-> action[-> UInt64] from (@units, @print) in G] from (@tier, @print) in G where [const owner G] {
     if (code == 0:UInt64) { return self.home }
@@ -72,4 +66,4 @@
     const ref otherRates = make Rates in g { standard = low; special = reduced };
-    action home = prepare(source, localRates);
-    action away = prepare(source, otherRates);
+    action home = source >>= localRates;
+    action away = source >>= otherRates;
     const ref catalog = make Catalog in g { home = home; away = away };
@@ -79,9 +73,6 @@
     action chooseMarket = route >>= catalog;
-    action live = join(chooseMarket) >>= fee;
+    action live = join(join(chooseMarket)) >>= fee;
     behave @print(1:UInt64);
     effect @market <- 0:UInt64;
-    action readMarket:[-> UInt64] from (@market, @print) in g = route;
-    val code <- readMarket();
-    const ref picked = if (code == 0:UInt64) { localRates } else { otherRates };
-    action chooseQuote = source >>= picked;
+    action chooseQuote = chooseMarket();
     action fixedMarket = join(chooseQuote) >>= fee;
```

**Installed limit.** The checked booter at 1259b0c stops at 45:8 on the nested return contract of the Catalog method, even without a client. The two fields alone pass. The method also passes when its result and both fields lose the inner invocation layer.

## Does one catalog suffice?

A [second installed client](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7832708649) retains a reference to the selected Rates. It observes both catalog writes correctly. Reverse the market test in ReadMarket and all three plans follow the new policy. Instead exchange the two returns inside Catalog. Only the live plan changes. The early client still chooses a field itself.

In the [private inferred trial](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#what-each-call-fixes), all clients use the catalog method. The edit above keeps the market decision in one place. The replay updates declaration introducers and infers incoming requirements. It executes both written joins. With markers on the methods as well as the readers, each stop shows exactly which receivers have run.

| Last step | Trace so far | Next input |
| --- | --- | --- |
| Prepare the live order | 1 | Market |
| Select a market | 1 9 11 2 | Tier |
| Select a quote | 1 9 11 2 10 12 3 | Quantity |

The catalog write before selection gives 551, 551, 751. Moving it after selection gives 551, 751, 1191. All 16 combinations of initial and final codes agreed. Calling the quote directly after a price update gives 1190. Adding the fee gives 1191. An intermediate cleanup failure leaves the caller’s previous quote callable at 750 and its pending scalar at 41.

**Why keep the intermediate calls?** A preliminary build passed the complete order yet printed zero when a caller saved the result of one join and invoked it without quantity. The [correction](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#what-changed-privately) preserves the remaining requirement at that return. The caller can still stop before supplying quantity.

Compared with the duplicated program, the [three complete orders](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#costs-and-limits) save nine lines, two regional requests and 48 requested bytes. Client object code grows by 2,384 bytes. The result covers one receiver owner, local niladic selections and a scalar final result. General cap substitution and [rebinding a local action](https://github.com/e-wrks/cod-lang/blob/8ea7fa3a14c40abe1bd418339ad26a508cf06283/design/ActionReceiverConstraints.md#what-does-rebinding-a-local-action-require) remain separate questions.
