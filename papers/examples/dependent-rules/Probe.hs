module Main (main) where

import Control.Applicative ((<|>))
import Control.Monad (forM_)
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as C
import Reference (Declaration(..), Parser, Span(..), byte, declaration,
                  frameName, inlineFrame, lexeme, limitedDecimal, note)
import System.Exit (die)
import Text.Megaparsec (eof, errorBundlePretty, errorOffset, getOffset, observing, runParser, try)

-- Place the fallback *inside* observing. An empty failure can reach it.
-- An error that escapes the choice was committed, even if no payload exists.
probe :: String -> Parser String -> B.ByteString -> IO ()
probe name rule input =
    case runParser inspect name input of
        Left failure -> die (errorBundlePretty failure)
        Right (result, cursor) ->
            putStrLn (unwords [name, result, "cursor", show cursor])
  where
    inspect = do
        reply <- observing (rule <|> pure "fallback")
        cursor <- getOffset
        pure (either (("committed " ++) . show . errorOffset) id reply, cursor)

payload :: Declaration -> String
payload (InlineFrame _ _ (Span first past, bytes)) =
    unwords ["payload", show first ++ ".." ++ show past, show (B.unpack bytes)]
payload _ = "unexpected declaration kind"

main :: IO ()
main = do
    let alias = C.pack "frame dispatch = notice"
    probe "short-head" ("opened" <$ (try frameName <* lexeme (byte '['))) alias
    probe "through-bracket" (payload <$> inlineFrame 0) alias
    probe "alias" ("accepted" <$ declaration) alias

    forM_ [("bad-count", "frame bad [x] = notice"),
           ("short-body", "frame p [2]:a"),
           ("complete", "frame p [1]:a")] $ \(name, text) -> do
        let input = C.pack text
        probe name (payload <$> inlineFrame 0) input
        probe (name ++ "-wide") (payload <$> try (inlineFrame 0)) input

    let readNote = payload <$> note 0
    probe "zero" readNote (C.pack "note z 0:")
    probe "space" readNote (C.pack "note leading 2 : x")
    probe "three-bytes" readNote (C.pack "note a 3:" <> B.pack [231,149,140])
    probe "overflow" readNote (C.pack "note n 4:ABCD")
    probe "trailing-rule" readNote (C.pack "note n 1:xy")
    probe "trailing-statement" ("accepted" <$ declaration) (C.pack "note n 1:xy")

    -- A matched control for Rejection.cod. Check the fallback's entry offset
    -- as well as the final cursor, since both arms can consume one byte.
    let number = limitedDecimal 3 "count" "too large"
        first = Nothing <$ try number
        second = Just <$> getOffset <* byte '4'
        observeChoice = (,) <$> (first <|> second) <*> getOffset
    case runParser observeChoice "rewind" (C.pack "4") of
        Left failure -> die (errorBundlePretty failure)
        Right (Just 0, 1) -> pure ()
        Right observed -> die ("unexpected rewind offsets " ++ show observed)

    -- Reuse a larger policy as the second arm of the same choice.
    let larger = limitedDecimal 4 "count" "large" <* eof
    case runParser (try number <|> larger) "alternative" (C.pack "4") of
        Left failure -> die (errorBundlePretty failure)
        Right 4 -> pure ()
        Right n -> die ("unexpected magnitude " ++ show n)
