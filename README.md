# Effects and composition in CoD

What does an operation keep from its construction, what does its caller supply, and what can another author add without changing it?

1. [Composing Operations with Different Lifetimes](papers/ComposingAcrossLifetimes.md) asks when a scoped callback and a reusable plan agree on binding time, feedback and cleanup.
2. [Effectful Lambda — The Ultimate Union of Values and Invaluables](papers/EffectfulLambda.md) asks what a call must preserve when a program needs a saved value and access to a live slot, a network inbox or a robot controller's serial port. [Two identical acknowledgments](papers/EffectfulLambda.md#two-acknowledgments-and-one-more-read) leave different messages for the next reader. With [OsOP & COP](papers/OsOP.md), the paper asks how [the same stored operands](papers/EffectfulLambda.md#can-the-call-signature-choose-a-policy) can give false two meanings.
3. [The Marginal Cost of Composition](papers/MarginalCostOfComposition.md) derives how much routing code changes when operations and enclosing scopes evolve independently.
4. [Software Defined HLVMs](papers/AlgebraicEffectsIsAllYouNeed.md) asks when a prebuilt reader can execute a new program expressed in an existing domain vocabulary.
5. [The Cost of Composable Parsing](papers/CostOfComposableParsing.md) asks whether recursive grammar composition in CoD can bound native stack use and approach the cost of handwritten parsing.
6. [What a Grammar Author Has to Write](papers/AuthoringComposableParsers.md) follows two CoD readers through grammar edits, failed alternatives and recovery. A separate experiment tests where to commit to a rule.
7. [OsOP & COP](papers/OsOP.md) reads [two lines of CoD](papers/OsOP.md#a-joint-venture-with-a-return-customer) twice. **Objects-Oriented Programming** asks who supplies the joint behavior of two readers. **Capability-Oriented Programming** asks what their result promises when a third reader arrives. The [paired experiment](papers/OsOP.md#when-the-right-type-makes-the-wrong-call) catches a wrong retry even when the result and cursor agree. [They have the authority. We have the `knowhow`.](papers/OsOP.md#will-the-real-cop-please-stand-up)

## Companion programs

The [action composition example](applications/monad/README.md) compares a [client](applications/monad/shipping.cod) of the [bundled monad library](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/booter/library/monad/__modu__.cod) with an [explicit-call implementation](applications/monad/__main__.cod). The examples use the same domain operations. The [protocol](applications/monad/protocol.md) explains what the traces establish about sequencing, mapping and short-circuiting, and what remains to test across separately compiled modules.

The [tile inspection comparison](papers/examples/ComposedTileReport.md) and [scoped audit](papers/examples/ScopedTileAudit.md) accompany the [Haskell program](papers/examples/ThreeBusinessTransformers.hs). The [domain-operation guide](docs/BuildingReusableDomainOperations.md) and [effect-composition guide](docs/ScopedEffectComposition.md) work through application use.

See the [language specification](https://github.com/e-wrks/cod-lang) for settled language rules.

For working papers, the abstract states the programming-language question, the proposed answer and what the paper shows. The conclusion states the guarantee or design choice that follows, its conditions, and what remains open.

Propose changes and record user decisions in this repository’s [issues](https://github.com/e-wrks/cod-effects/issues) and [pull requests](https://github.com/e-wrks/cod-effects/pulls).
