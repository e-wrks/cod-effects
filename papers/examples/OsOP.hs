{-# LANGUAGE FlexibleInstances, FunctionalDependencies, MultiParamTypeClasses #-}
{-# LANGUAGE GeneralizedNewtypeDeriving #-}
-- One candidate for the question shared with Effectful Lambda.
-- The parameter k records what can compose. Running the result tests that promise.
module Main (main) where

import Control.Exception (Exception, catch, throwIO, try)
import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Reader (ReaderT(..))
import Data.IORef

data Ordinary
data Predicate
data Parser
newtype Action k a = Action { body :: ReaderT (IORef Int) IO a }
    deriving (Functor, Applicative, Monad)

invoke :: Action k a -> IO a
invoke p = newIORef 0 >>= runReaderT (body p)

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

-- The cursor belongs to one invocation. The external log records even
-- abandoned work. Only an ordinary Reject can enter the right arm.
data Reject = Reject deriving (Eq, Show)
instance Exception Reject
instance Policy Parser a where
    choose (Action p) (Action q) = Action $ ReaderT $ \cursor -> do
        entry <- readIORef cursor
        let arm rule = runReaderT rule cursor `catch` \Reject ->
                writeIORef cursor entry >> throwIO Reject
        arm p `catch` \Reject -> arm q

infixl 3 <|>
(<|>) :: (Presents l k a, Presents r k a, Policy k a) => l -> r -> Action k a
l <|> r = choose (present l) (present r)

-- An integration module could supply these instances for external types.
newtype Gate = Gate (IO Bool)
newtype Token = Token (IO Bool)
instance Presents Gate Predicate Bool where present (Gate p) = Action (liftIO p)
instance Presents Token Parser Bool where present (Token p) = Action (liftIO p)

-- Three implementations have the same input and result types. The trace
-- records even a fallback that fails without moving the final cursor.
data Boundary = Blind | Committed | Backtrack
    deriving Show
type Visits = [(Int, Int)]

probe :: Boundary -> String -> (Either Reject Char, Int, Visits) -> IO ()
probe = runProbe False

runProbe :: Bool -> Boundary -> String -> (Either Reject Char, Int, Visits) -> IO ()
runProbe needSuffix boundary input expected = do
    cursor <- newIORef 0
    visits <- newIORef []
    let letter :: Int -> Char -> Action Parser Char
        letter tag wanted = Action $ ReaderT $ \position -> do
            offset <- readIORef position
            modifyIORef' visits ((tag,offset) :)
            case drop offset input of
                ch:_ | ch == wanted -> writeIORef position (offset + 1) >> pure ch
                _ -> throwIO Reject
        left = twice (letter 10 'a') (\_ -> letter 20 'r') pure
        fallback = if needSuffix then letter 30 'a' >> letter 40 'z' else letter 30 'a'
        run p = runReaderT (body p) cursor
        -- Historical control and a deliberately broken retry.
        rule = case boundary of
            Committed -> run left `catch` \Reject -> do
                now <- readIORef cursor
                if now == 0 then run fallback else throwIO Reject
            Blind -> run left `catch` \Reject -> run fallback
            Backtrack -> run (left <|> fallback)
    answer <- try rule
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
        start = Action (liftIO a) :: Action Ordinary Bool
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
        fallback = Action (liftIO $ leaf 30 (pure 7)) :: Action Parser Int
    check "ordinary" (twice start (\x -> Action (liftIO $ leaf 20 (pure (not x)))) pure)
                     (True, [10,20])
    check "gate" (gates <|> Gate c) (True, [10,20,30])
    check "token" (tokens <|> Token c) (False, [10])
    check "retry" (miss <|> tokens) (False, [40,10])
    check "gate pairs" (gates <|> (Gate b <|> Gate c)) (True, [10,20,20,30])
    check "token pairs" (tokens <|> (Token b <|> Token c)) (False, [10])
    check "bound gates" (keep gates <|> Gate c) (True, [10,20,30])
    check "bound tokens" (keep tokens <|> Token c) (False, [10])
    check "mapped" (mapped <|> fallback) (0, [10])
    probe Backtrack "ar" (Right 'r', 2, [(10,0),(20,1)])
    -- Empty rejection still permits a second visit at the original cursor.
    probe Backtrack "bb" (Left Reject, 0, [(10,0),(30,0)])
    probe Committed "ab" (Left Reject, 1, [(10,0),(20,1)])
    -- Preserve the counterexample. Blind agrees on failure and position
    -- with Committed, but it makes one extra, observable call at byte 1.
    probe Blind "ab" (Left Reject, 1, [(10,0),(20,1),(30,1)])
    probe Backtrack "ab" (Right 'a', 1, [(10,0),(20,1),(30,0)])
    runProbe True Backtrack "ax" (Left Reject, 0, [(10,0),(20,1),(30,0),(40,1)])
