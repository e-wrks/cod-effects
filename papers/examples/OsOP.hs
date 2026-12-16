{-# LANGUAGE FlexibleInstances, FunctionalDependencies, MultiParamTypeClasses #-}
{-# LANGUAGE GeneralizedNewtypeDeriving #-}
-- One candidate for the question shared with Effectful Lambda.
-- The parameter k records what can compose. Running the result tests that promise.
module Main (main) where

import Control.Exception (Exception, catch, throwIO, try)
import Control.Monad (unless)
import Data.IORef

data Ordinary
data Predicate
data Parser
newtype Action k a = Action { invoke :: IO a }
    deriving (Functor, Applicative, Monad)

-- Same helper as CommittedBind.hs. Only its caller uses choice.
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

-- This simple instance assumes every rejection permits retry. The cases
-- with a cursor below deliberately test what happens outside that assumption.
data Reject = Reject deriving (Eq, Show)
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

-- Three implementations have the same input and result types. The trace
-- records even a fallback that fails without moving the final cursor.
data Boundary = Blind | Committed | Attempt
    deriving Show
type Visits = [(Int, Int)]

probe :: Boundary -> String -> (Either Reject Char, Int, Visits) -> IO ()
probe boundary input expected = do
    cursor <- newIORef 0
    visits <- newIORef []
    let letter :: Int -> Char -> Action Parser Char
        letter tag wanted = Action $ do
            offset <- readIORef cursor
            modifyIORef' visits ((tag,offset) :)
            case drop offset input of
                ch:_ | ch == wanted -> writeIORef cursor (offset + 1) >> pure ch
                _ -> throwIO Reject
        left = twice (letter 10 'a') (\_ -> letter 20 'r') pure
        fallback = letter 30 'a'
        -- For this forward-only input, the entry offset is sufficient to
        -- detect consumption. The full parser also owes hints and rollback.
        ordered :: Action Parser Char
        ordered = Action $ do
            entry <- readIORef cursor
            invoke left `catch` \Reject -> do
                now <- readIORef cursor
                if now == entry then invoke fallback else throwIO Reject
        rewind :: Action Parser Char
        rewind = Action $ do
            entry <- readIORef cursor
            invoke left `catch` \Reject -> writeIORef cursor entry >> throwIO Reject
        rule = case boundary of
            Blind -> left <|> fallback
            Committed -> ordered
            Attempt -> rewind <|> fallback
    answer <- try (invoke rule)
    offset <- readIORef cursor
    trace <- reverse <$> readIORef visits
    let result = (answer, offset, trace)
    unless (result == expected) (fail (show result))
    putStrLn (show (boundary, input, result))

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
    probe Committed "ar" (Right 'r', 2, [(10,0),(20,1)])
    -- Empty rejection still permits a second visit at the original cursor.
    probe Committed "bb" (Left Reject, 0, [(10,0),(30,0)])
    probe Committed "ab" (Left Reject, 1, [(10,0),(20,1)])
    -- Preserve the counterexample. Blind agrees on failure and position
    -- with Committed, but it makes one extra, observable call at byte 1.
    probe Blind "ab" (Left Reject, 1, [(10,0),(20,1),(30,1)])
    probe Attempt "ab" (Right 'a', 1, [(10,0),(20,1),(30,0)])
