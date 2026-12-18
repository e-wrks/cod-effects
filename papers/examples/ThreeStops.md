# Can the caller keep just the quote?

[Two invocation layers](DeferredChoices.md) let a client choose a market early and leave pricing for later. Now the client may want to commit to a particular quote while leaving the quantity open. This distinguishes three uses of the same catalog.

| What was selected earlier? | Work still to do | Total at ten units |
| --- | --- | ---: |
| Nothing | Choose away, choose its special rate of 55, price, add one | 551 |
| Home market | Choose home's current special rate of 75, price, add one | 751 |
| Home's standard quote | Read the selected receiver's updated price of 119, price, add one | 1191 |

All three orders see the same final supplies. The last order keeps the quote's identity. The price was 115 when the client selected it. Saving that number instead would give 1151.

[An order built in a loop](BundledOrders.md) increases the depth of the receiver graph while keeping the public price contract fixed. A single invocation runs the nested calculations. Here the caller can also stop between selections and keep an intermediate action.

## Does one catalog suffice?

The [single-catalog program](https://github.com/e-wrks/cod-seed/blob/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops/Nested.cod) keeps the market decision in one place. Each catalog entry selects a quote. A quote prices the order. Invoking the result of `join` runs the selector and then the selected action. Here are the three plans, omitting the trace markers.

```cod
action chooseMarket = route >>= catalog
action live = join(join(chooseMarket)) >>= fee
effect @market <- 0:UInt64
action chooseQuote = chooseMarket()
action fixedMarket = join(chooseQuote) >>= fee
effect @tier <- 0:UInt64
action chosen = chooseQuote()
action fixedQuote = chosen >>= fee
```

The [private replay](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#what-each-call-fixes) updated the declaration introducers and inferred incoming requirements. With markers on the methods and readers, the trace shows exactly which receivers have run.

| Last step | Trace so far | Next input |
| --- | --- | --- |
| Prepare the live order | 1 | Market |
| Select a market | 1 9 11 2 | Tier |
| Select a quote | 1 9 11 2 10 12 3 | Quantity |

Set the final market code to zero. Compare replacing `catalog.home` with `catalog.away` just before and just after choosing the market. An [earlier caller](https://github.com/e-wrks/cod-effects/blob/94258171b212fde33ed2783204eade3f871adc62/papers/examples/ThreeStops.md#a-change-the-duplicate-branch-misses) repeated the selection in client code. It missed the first change and gave 551, 751, 1191 in both cases.

The catalog write before selection gives 551, 551, 751. Moving it after selection gives 551, 751, 1191. All 16 combinations of initial and final codes agreed. Calling the quote directly after a price update gives 1190. Adding the fee gives 1191. An intermediate cleanup failure leaves the caller’s previous quote callable at 750 and its pending scalar at 41.

**Why keep the intermediate calls?** A preliminary build passed the complete order yet printed zero when a caller saved the result of one join and invoked it without quantity. The [correction](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#what-changed-privately) preserves the remaining requirement at that return. The caller can still stop before supplying quantity.

Compared with the duplicated program, the [three complete orders](https://github.com/e-wrks/cod-seed/tree/afbe6ad4ff318c9295458344d14409ea434fb12b/workloads/level-3/three-stops#costs-and-limits) save nine lines, two regional requests and 48 requested bytes. Client object code grows by 2,384 bytes. The result covers one receiver owner, local niladic selections and a scalar final result. General cap substitution and [rebinding a local action](https://github.com/e-wrks/cod-lang/blob/8ea7fa3a14c40abe1bd418339ad26a508cf06283/design/ActionReceiverConstraints.md#what-does-rebinding-a-local-action-require) remain separate questions.
