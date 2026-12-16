{-# LANGUAGE FlexibleInstances, FunctionalDependencies, MultiParamTypeClasses #-}
{-# LANGUAGE GeneralizedNewtypeDeriving #-}
module Main where

import Control.Exception (Exception, catch, throwIO)
import Control.Monad (unless)
import Data.IORef

data Ordinary
data Predicate
data Parser
newtype Action k a = Action { invoke :: IO a }
    deriving (Functor, Applicative, Monad)

-- A caller knows only Monad. Sequencing retains the computation family.
twice :: Monad m => m a -> (a -> m b) -> (b -> m c) -> m c
twice p k h = p >>= k >>= h

-- An object presents one policy and normal result at this boundary.
class Presents r k a | r -> k a where
    present :: r -> Action k a

instance Presents (Action k a) k a where
    present = id

class Policy k a where
    choose :: Action k a -> Action k a -> Action k a

instance Policy Predicate Bool where
    choose (Action p) (Action q) = Action (p >>= \ok -> if ok then pure True else q)

-- Only empty success and retryable rejection are modelled.
data Reject = Reject deriving Show
instance Exception Reject
instance Policy Parser a where
    choose (Action p) (Action q) = Action (catch p (\Reject -> q))

infixl 3 <|>
(<|>) :: (Presents l k a, Presents r k a, Policy k a) => l -> r -> Action k a
l <|> r = choose (present l) (present r)

-- An integration module could supply these instances for external types.
newtype Gate = Gate (IO Bool)
newtype Token = Token (IO Bool)
instance Presents Gate Predicate Bool where present (Gate p) = Action p
instance Presents Token Parser Bool where present (Token p) = Action p

main :: IO ()
main = do
    visits <- newIORef ([] :: [Int])
    let leaf n answer = modifyIORef' visits (n :) >> answer
        a = leaf 10 (pure False)
        b = leaf 20 (pure False)
        c = leaf 30 (pure True)
        start = Action a :: Action Ordinary Bool
        observe label job expected = do
            writeIORef visits []
            value <- job
            seen <- reverse <$> readIORef visits
            unless ((value, seen) == expected) (fail label)
            putStrLn (label ++ " " ++ show (value, seen))
        check label rule = observe label (invoke rule)
        gates = Gate a <|> Gate b
        tokens = Token a <|> Token b
        miss = Token (leaf 40 (throwIO Reject))
        keep x = twice x pure pure
        mapped = fromEnum <$> tokens
        fallback = Action (leaf 30 (pure 7)) :: Action Parser Int
    check "ordinary" (twice start (\x -> Action (leaf 20 (pure (not x)))) pure)
                     (True, [10,20])
    check "gate" (gates <|> Gate c) (True, [10,20,30])
    check "token" (tokens <|> Token c) (False, [10])
    check "retry" (miss <|> tokens) (False, [40,10])
    check "gate pairs" (gates <|> (Gate b <|> Gate c)) (True, [10,20,20,30])
    check "token pairs" (tokens <|> (Token b <|> Token c)) (False, [10])
    check "bound gates" (keep gates <|> Gate c) (True, [10,20,30])
    check "bound tokens" (keep tokens <|> Token c) (False, [10])
    check "mapped" (mapped <|> fallback) (0, [10])
