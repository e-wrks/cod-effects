-- Integer fragment of the fixed-answer machine in Effectful Lambda.
-- Twice a b denotes shift k. k(a) + k(b). Stop n denotes shift k. n.
module Main (main) where

import Control.Monad (unless)
import Control.Monad.Trans.Cont (Cont, reset, runCont, shift)
import Data.List (find)

data Term = Lit Int | Add Term Term | Delimit Term | Twice Int Int | Stop Int
    deriving Show

reference :: Term -> Cont Int Int
reference (Lit n) = pure n
reference (Add l r) = (+) <$> reference l <*> reference r
reference (Delimit t) = reset (reference t)
reference (Twice a b) = shift (\k -> pure (k a + k b))
reference (Stop n) = shift (\_ -> pure n)

data Frame = AwaitRight Term | AddLeft Int | Again Segment Int
type Segment = [Frame]
type Outer = [Segment]
data State = Eval Term Segment Outer
           | Deliver Int Segment Outer
           | Invoke Segment Int Segment Outer
data Answer = Done Int | Next State
data Strategy = Reinstall | DropCaller | Splice

-- This shift discards only the driver's Done context. The source program's
-- captured segment and caller are explicit data inside the next state.
next :: State -> Cont Answer Int
next s = shift (\_ -> pure (Next s))

step :: Strategy -> State -> Cont Answer Int
step policy state = case state of
    Eval (Lit n) k m       -> next (Deliver n k m)
    Eval (Add l r) k m     -> next (Eval l (AwaitRight r : k) m)
    Eval (Delimit t) k m   -> next (Eval t [] (k : m))
    Eval (Twice a b) k m   -> next (Invoke k a [Again k b] m)
    Eval (Stop n) _ m      -> next (Deliver n [] m)
    Invoke s x caller m    -> case policy of
        Reinstall  -> next (Deliver x s (caller : m))
        DropCaller -> next (Deliver x s m)
        Splice     -> next (Deliver x (s ++ caller) m)
    Deliver x (AwaitRight r : k) m -> next (Eval r (AddLeft x : k) m)
    Deliver x (AddLeft l : k) m    -> next (Deliver (l + x) k m)
    Deliver x (Again s b : k) m    -> next (Invoke s b (AddLeft x : k) m)
    Deliver x [] (k : m)           -> next (Deliver x k m)
    Deliver x [] []                -> pure x

drive :: Strategy -> State -> Int
drive policy s = case runCont (reset (Done <$> step policy s)) id of
    Done r  -> r
    Next s' -> drive policy s'

observe :: Term -> (Int, Int, Int, Int)
observe t = (runCont (reference t) id, run Reinstall, run DropCaller, run Splice)
  where
    run policy = drive policy (Eval t [] [])

-- All terms up to this height over these three leaves. An outer delimiter
-- admits a shift even when the generated term has no explicit Delimit.
terms :: Int -> [Term]
terms h = [Lit 1, Twice 1 2, Stop 10] ++
    if h == 0 then [] else map Delimit ts ++ [Add l r | l <- ts, r <- ts]
  where
    ts = terms (h - 1)

main :: IO ()
main = do
    let twice = Delimit (Add (Lit 1) (Twice 2 3))
        nested = Delimit (Add (Twice 1 2) (Stop 10))
        results = (observe twice, observe nested)
    unless (results == ((7, 7, 3, 7), (20, 20, 10, 10))) (fail (show results))
    print results
    let cases = map Delimit (terms 3)
        agrees t = let (expected, actual, _, _) = observe t in expected == actual
    case find (not . agrees) cases of
        Just t  -> fail (show (t, observe t))
        Nothing -> print (length cases)
