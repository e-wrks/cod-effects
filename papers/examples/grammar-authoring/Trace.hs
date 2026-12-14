module Trace (main) where

import qualified Data.ByteString.Char8 as B
import Data.List.NonEmpty (NonEmpty(..), toList)
import qualified Data.Set as Set
import Main (Declaration(..), Entry(..), Expr(..), Span(..), fixities, sourceFile)
import Text.Megaparsec (ErrorItem(..), ParseError(..), runParser)

-- The CoD file links published declarations from newest to oldest.
-- Print diagnostics in source order and published trees in reverse order.
main :: IO ()
main = do
    input <- B.readFile "arguments.cost"
    case runParser (sourceFile (fixities flipped) True) "arguments.cost" input of
        Left err -> fail (show err)
        Right rows -> do
            let errors = [e | Recovered e <- rows]
                roots = [x | Accepted x <- rows]
            print (length errors)
            mapM_ diagnostic errors
            print (length roots)
            mapM_ declaration (reverse roots)
  where
    flipped = False
    diagnostic (TrivialError offset (Just (Tokens (_ :| []))) expected) = do
        print offset
        case map label (Set.toList expected) of
            ["term"] -> print (1 :: Int)
            ["closing parenthesis", "term"] -> print (2 :: Int)
            [")"] -> print (3 :: Int)
            ["="] -> print (4 :: Int)
            xs -> fail (show xs)
    diagnostic other = fail (show other)
    label (Label chars) = toList chars
    label (Tokens (41 :| [])) = ")"
    label (Tokens (61 :| [])) = "="
    label _ = error "unexpected token expectation"
    declaration (Cost location name root) = do
        case (B.unpack name, flipped, root) of
            ("chain", False, Binary _ '+' (Binary _ '+' _ _) _) -> pure ()
            ("chain", True, Binary _ '+' _ (Binary _ '+' _ _)) -> pure ()
            ("chain", _, _) -> fail "wrong associativity"
            ("priority", False, Binary _ '+' _ (Binary _ '*' _ _)) -> pure ()
            ("priority", True, Binary _ '*' (Binary _ '+' _ _) _) -> pure ()
            ("priority", _, _) -> fail "wrong precedence"
            _ -> pure ()
        bounds location
        mapM_ (print . fromEnum) (B.unpack name)
        print (0 :: Int)
        tree root
    bounds (Span first past) = print first >> print past
    tree (Name location _) = print (1 :: Int) >> bounds location
    tree (Call location (Span _ namePast) _ children) = do
        print (2 :: Int)
        bounds location
        print namePast
        mapM_ tree children
        print (0 :: Int)
    tree (Group location child) = print (3 :: Int) >> bounds location >> tree child
    tree (Binary location op left right) = do
        print (4 :: Int)
        bounds location
        print (fromEnum op)
        tree left
        tree right
    tree _ = fail "outside the argument-list experiment"
