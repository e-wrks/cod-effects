# How deep can an order grow without changing its action type?

A library can return a new price computation with the same invocation contract as either of its inputs. Can the caller feed it straight back into the same operation, choose the number of layers in a loop and wait until billing to supply a quantity?

**Yes, for the concrete price contract below.** The checked 1259b0c booter ran this example with the earlier explicit `from` lists. A product and a bundle each expose `[-> UInt64] from (@units)` in the same owner. The bundle stores two selections. Its call method invokes the first under a fixed quantity and the second under the caller's restored quantity. The public type stays the same at every depth.

This differs from [saving the result of each choice](ThreeStops.md). There the caller receives another action and decides when to invoke it. Here the caller invokes one action to obtain a number. Its receiver calls the two children, which can themselves be bundles.

## One call, several quantities

At depth two, start with product A at 7. Add a bundle that prices its included A at two units and charges for product B at 11 per extra unit. Add another bundle around that whole computation. It asks for three units of the inner bundle, then charges for B again at the customer's quantity.

| Call | Quantities seen at the leaves | Calculation | Answer |
| --- | --- | --- | ---: |
| Saved invoice at five | 2, 3, 5 | 7 × 2 + 11 × 3 + 11 × 5 | 102 |
| Same invoice under nine | 2, 3, 9 | 7 × 2 + 11 × 3 + 11 × 9 | 146 |
| After restoring five | 2, 3, 5 | 7 × 2 + 11 × 3 + 11 × 5 | 102 |
| Same invoice after editing A and B | 2, 3, 5 | 13 × 2 + 17 × 3 + 17 × 5 | 162 |
| Replacement in the cart | 2, 5 | 17 × 2 + 17 × 5 | 119 |

The cart already holds the replacement before the first order. The saved invoice still uses A, and it observes the later rate changes. Reading the cart again or caching the old price would change these answers.

## Running the example

Save this as `__main__.cod` and run `cod-booter --run __main__.cod` with the checked [1259b0c revision](https://github.com/e-wrks/cod-seed/blob/1259b0c55853a4838c57dacbc60ad5883f509dd4/README.md). The first output is marker 1 after assembly. The next five numbers are the answers above.

```cod
using symbol "std:io" @print
val symbol @units:UInt64;
region Shop {}

data Product { rate:UInt64 }
const proc Product.(())() -> UInt64 from (@units) { return self.rate * @units }

proc charge(action p:[-> UInt64] from (@units) in G) -> UInt64 where [const owner G] {
    return p()
}

data Bundle[owner G] {
    fixed:UInt64,
    action included:[-> UInt64] from (@units) in G,
    action extra:[-> UInt64] from (@units) in G,
}
proc (const Bundle in G).(())() -> UInt64 from (@units) where [const owner G] {
    val base <- 0:UInt64;
    {{
        effect @units <- self.fixed;
        base <- charge(self.included)
    }};
    return base + charge(self.extra)
}

data Cart[owner G] { action head:[-> UInt64] from (@units) in G }
proc bundle(count:UInt64,
    action first:[-> UInt64] from (@units) in G,
    action rest:[-> UInt64] from (@units) in G)
    -> action[-> UInt64] from (@units) in G where [owner G] {
    const ref next = make Bundle in G { fixed <- count; included = first; extra = rest };
    action result:[-> UInt64] from (@units) in G = next;
    return result
}
proc demo(depth:UInt64) -> void {
    own region g:Shop <- make region {};
    const ref a = make Product in g { rate <- 7:UInt64 };
    const ref b = make Product in g { rate <- 11:UInt64 };
    action x:[-> UInt64] from (@units) in g = a;
    action y:[-> UInt64] from (@units) in g = b;
    const ref cart = make Cart in g { head = x };
    val i <- 0:UInt64;
    while (i < depth) {
        cart.head = bundle(i + 2:UInt64, cart.head, y);
        i <- i + 1:UInt64
    };
    action invoice = cart.head;
    cart.head = bundle(2:UInt64, y, y);
    behave @print(1:UInt64);
    effect @units <- 5:UInt64;
    behave @print(charge(invoice));
    {{
        effect @units <- 9:UInt64;
        behave @print(charge(invoice))
    }};
    behave @print(charge(invoice));
    a.rate <- 13:UInt64;
    b.rate <- 17:UInt64;
    behave @print(charge(invoice));
    behave @print(charge(cart.head))
}
demo(2:UInt64);
```

## What distinguishes the calls?

* **Trace the leaves.** Add `@print` to each incoming list and print `@units` just before Product returns. Stop after marker 1 without installing a quantity. Even at depth 64 the marker is the only output. Restoring the calls gives the visit order in the table at depth two. Assembly creates receivers and writes fields. No product runs until an order invokes it.
* **Change the scope.** Move the installation and first charge out of their double braces into the enclosing method body. Both children now see the fixed quantity. The first three answers become 69, 69, 69. Keep the original scopes and remove the customer's outer installation and first call. The temporary nine no longer covers the call after its scope ends. Checking rejects the program.
* **Reuse one selection twice.** Replace the cart's new head with `bundle(3:UInt64, invoice, invoice)`. After editing the prices, the last call visits quantities 2, 3, 3 and then 2, 3, 5. The two calls of the same invoice give 128 and 162, totaling 290. An implementation cannot reuse the first answer merely because the selected receiver is the same.
* **Change the depth.** The same demo body worked at 0, 1, 2, 3, 4, 8, 16, 32 and 64 layers. At 64 the first three totals were 23631, 23675 and 23631. The loop allocates one Bundle per layer before the separate cart replacement. Calling this chain nests calls with depth. These runs establish neither a stack bound nor arbitrary depth.

**Limits.** Returning next directly in place of the explicit action binding stops at 32:5. Replacing the cart field with an explicitly typed local action updated inside the loop stops at 44:9. The historical program uses an explicit presentation and a same-owner field. The example establishes no general callable storage or cap inference rule.

## Can the outer call promise an empty environment?

A [proposed receiver](https://github.com/e-wrks/cod-lang/blob/8618cbee90f95f47cd8efdf3654b9d1a312b832e/design/ActionReceiverConstraints.md#can-a-composite-call-the-same-helper-again) stores the saved invoice for two uses. Estimate installs three units for the first call and five for the second. Its client wants to invoke Estimate under Ordinary, whose ceiling is empty. Can both installations together justify that promise?

The installed explicit-list control invoked the estimate directly at depth two. The totals were 80 + 102 = 182 at the initial prices and 128 + 162 = 290 after both price edits. The leaves read 2, 3, 3 and then 2, 3, 5 in each run. Removing either local installation failed the empty-list check even with eleven units available in the customer.

With the outer receiver and action both declaring units, the same edits distinguish which call reaches the customer. Removing the first installation gives 270 and 426. Removing the second gives 248 and 392. With both installations present the amounts stay 182 and 290. The written outer list still requires the customer supply.

The [same private compiler](https://github.com/e-wrks/cod-seed/tree/c1e6ed7fc4eeea19fb7e708268f7e448a9dc2a99/workloads/level-3/cap-reentry#native-result-on-216b763) ran the two proposed callers unchanged. Estimate presents Ordinary and calls its child twice through Price. The generic charge procedure invokes the outer action, the invoice and its children. At depth two it enters eleven times for one estimate. Both local installations are necessary for admission to Ordinary. A fresh Price presentation still requires the customer supply on invocation even if Estimate supplies both child calls.

## What does sharing save?

The original loop adds the previous plan and a product to each new Bundle. Now pass `cart.head` for **both** action inputs at each iteration. At depth seven, the assembly still constructs seven bundles before replacing the cart head. Yet every invocation of a bundle enters the previous plan twice. Each invoice reaches the product 128 times. Two invoices in Estimate reach it 256 times.

| Depth seven | Original loop | Previous plan in both positions |
| --- | ---: | ---: |
| Bundles added in the loop | 7 | 7 |
| Product calls per invoice | 8 | 128 |
| Product calls per estimate | 16 | 256 |
| Entries to charge per estimate, including Estimate itself | 31 | 511 |

The [private Estimate program](https://github.com/e-wrks/cod-seed/blob/c1e6ed7fc4eeea19fb7e708268f7e448a9dc2a99/workloads/level-3/cap-reentry/Estimate.cod) with the repeated child gave 5,292 at rate 7 and 9,828 at rate 13. The 256 quantities summed to 756 on each run. The same product receiver is reached through different installations. Its identity alone cannot determine a result. The original and modified loops each add [one regional reservation per layer](https://github.com/e-wrks/cod-seed/tree/c1e6ed7fc4eeea19fb7e708268f7e448a9dc2a99/workloads/level-3/cap-reentry#reuse-and-measured-cost) in the measured configuration. The amount of work at billing depends on how often each child is invoked.
