{-# LANGUAGE MagicHash, UnboxedTuples #-}
module Main (main) where

import Control.Monad (unless)
import Control.Monad.Trans.Cont (reset, runCont, shift)
import Data.IORef (modifyIORef', newIORef, readIORef)
import GHC.Exts (PromptTag#, control0#, newPromptTag#, prompt#)
import GHC.IO (IO(..), unIO)

data Prompt a = Prompt (PromptTag# a)

newPrompt :: IO (Prompt a)
newPrompt = IO $ \s -> case newPromptTag# s of
    (# next, tag #) -> (# next, Prompt tag #)

delimit :: Prompt a -> IO a -> IO a
delimit (Prompt tag) (IO body) = IO (prompt# tag body)

abortTo :: Prompt a -> a -> IO b
abortTo (Prompt tag) answer = IO (control0# tag (\_ -> unIO (pure answer)))

data Event = Won Int | WindowClosed

dispatch :: Prompt () -> Prompt Int -> Event -> IO a
dispatch app game event = case event of
    Won score    -> abortTo game score
    WindowClosed -> abortTo app ()

observe :: Event -> IO [String]
observe event = do
    app <- newPrompt
    game <- newPrompt
    output <- newIORef []
    let record s = modifyIORef' output (s :)
    delimit app $ do
        outer <- delimit game $ do
            inner <- delimit game (dispatch app game event)
            record ("inner " ++ show inner)
            dispatch app game (Won (inner + 1))
        record ("score " ++ show outer)
    record "after app"
    reverse <$> readIORef output

main :: IO ()
main = do
    won <- observe (Won 42)
    quit <- observe WindowClosed
    let resumed = runCont (reset $ do
            x <- shift (\k -> pure (k 2 + k 3))
            pure (1 + x)) id :: Int
    unless (won == ["inner 42", "score 43", "after app"]
            && quit == ["after app"] && resumed == 7)
        (fail (show (won, quit, resumed)))
    print (won, quit, resumed)
