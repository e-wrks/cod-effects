-- Reference observations for Effectful Lambda and OsOP.
-- A caller can use choice after twice even though twice knows only Monad.
module Main (main) where

import Control.Applicative ((<|>))
import Control.Monad (unless)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.State.Strict (State, modify', runState)
import Data.Void (Void)
import Text.Megaparsec (ParsecT, errorOffset, getOffset, observing, runParserT, try)
import Text.Megaparsec.Char (char)

twice :: Monad m => m a -> (a -> m b) -> (b -> m c) -> m c
twice p k h = p >>= k >>= h

-- Keep the visits outside the parser's rollback. The second number is the
-- offset at entry, so the trace distinguishes retry from restored retry.
type Visits = [(Int, Int)]
type Parser = ParsecT Void String (State Visits)

letter :: Int -> Char -> Parser Char
letter tag expected = do
    offset <- getOffset
    lift (modify' ((tag, offset) :))
    char expected

check :: String -> String -> Parser Char -> (Either Int Char, Int, Visits) -> IO ()
check label input rule expected = do
    let watched = (,) <$> observing rule <*> getOffset
    case runState (runParserT watched label input) [] of
        (Left err, _) -> fail (show err)
        (Right (answer, cursor), visits) -> do
            let result = (either (Left . errorOffset) Right answer, cursor, reverse visits)
            unless (result == expected) (fail (label ++ " " ++ show result))
            putStrLn (label ++ " " ++ show result)

main :: IO ()
main = do
    let left = twice (letter 10 'a') (\_ -> letter 20 'r') pure
        fallback = letter 30 'a'
    check "success" "ar" (left <|> fallback)
        (Right 'r', 2, [(10,0),(20,1)])
    check "committed" "ab" (left <|> fallback)
        (Left 1, 1, [(10,0),(20,1)])
    check "attempt" "ab" (try left <|> fallback)
        (Right 'a', 1, [(10,0),(20,1),(30,0)])
