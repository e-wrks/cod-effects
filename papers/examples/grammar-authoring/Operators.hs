{-# LANGUAGE LambdaCase #-}

-- Reference grammar for one file. All input in this experiment is ASCII.
module Main where

import Control.Monad (void, when)
import Data.Char (isAscii, isAsciiLower)
import Data.Functor (($>))
import Data.List (intercalate)
import qualified Data.List.NonEmpty as NE
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import System.Environment (getArgs)
import System.Exit (die)
import Text.Megaparsec hiding (Token, parse)
import Text.Megaparsec.Char (char, hspace, string)
import qualified Text.Megaparsec.Char.Lexer as L

data Token = Tok { spelling :: String, start :: Int } deriving (Eq, Ord)
data Assoc = Lft | Rgt | Non deriving (Eq, Show)
data Fixity = Fixity Assoc Integer deriving Eq
data Decl = Decl Token Fixity
type Operators = Map.Map String Decl

data Expr = Name Token | Group Int Expr Int | Call Token [Expr] Int
          | Binary Expr Token Decl Expr
data Problem = Unknown Token | Conflict Token Token | Ambiguous Token Token
    deriving (Eq, Ord)
type Parser = Parsec Problem String
data Row = Define Decl | Reuse Token Decl | Parsed Expr | Rejected (ParseError String Problem)

-- A pending declaration becomes visible only after the line terminator.
source :: Parser [Row]
source = rows Map.empty
  where
    statement ops = declaration ops <|> Parsed <$> expression ops
    rows ops = (eof $> []) <|> do
        row <- withRecovery recover (space0 *> statement ops <* end)
        let next = case row of
                Define d@(Decl sym _) -> Map.insert (spelling sym) d ops
                _ -> ops
        (row :) <$> rows next
    end = label "end of statement" (void (char '\n') <|> eof)
    recover err = Rejected err <$ takeWhileP Nothing (/= '\n') <* end

declaration :: Operators -> Parser Row
declaration ops = do
    assoc <- Lft <$ keyword "infixl" <|> Rgt <$ keyword "infixr" <|> Non <$ keyword "infix"
    rank <- lexeme L.decimal
    sym <- between (punct '(') (punct ')') symbol
    let fixity = Fixity assoc rank
    case Map.lookup (spelling sym) ops of
        Nothing -> pure (Define (Decl sym fixity))
        Just old@(Decl original previous)
            | fixity == previous -> pure (Reuse sym old)
            | otherwise -> reject sym (Conflict sym original)

-- Leave a weaker operator for the caller. Group and argument entries start fresh.
expression :: Operators -> Parser Expr
expression ops = climb Nothing
  where
    climb parent = term >>= more
      where
        more lhs = optional (lookAhead symbol) >>= \case
            Nothing -> pure lhs
            Just op -> case Map.lookup (spelling op) ops of
                Nothing -> reject op (Unknown op)
                Just d@(Decl _ fixity) ->
                    case decide parent fixity of
                        Yield -> pure lhs
                        Clash previous -> reject op (Ambiguous op previous)
                        Take -> do
                            void symbol
                            rhs <- climb (Just (op, fixity))
                            more (Binary lhs op d rhs)

    term = label "term" (grouped <|> named)
    grouped = Group <$> getOffset <* punct '(' <*> climb Nothing <*> close
    named = do
        name <- identifier
        let arguments = climb Nothing `sepBy` punct ','
        suffix <- optional (punct '(' *> (Call name <$> arguments <*> close))
        pure (maybe (Name name) id suffix)
    close = lexeme (char ')' *> getOffset)

data Decision = Take | Yield | Clash Token

decide :: Maybe (Token, Fixity) -> Fixity -> Decision
decide Nothing _ = Take
decide (Just (op, Fixity a p)) (Fixity b q)
    | q > p = Take
    | q < p = Yield
    | a == Lft && b == Lft = Yield
    | a == Rgt && b == Rgt = Take
    | otherwise = Clash op

reject :: Token -> Problem -> Parser a
reject at problem = parseError (FancyError (start at) (Set.singleton (ErrorCustom problem)))

lexeme :: Parser a -> Parser a
lexeme = L.lexeme space0

space0 :: Parser ()
space0 = hidden hspace

punct :: Char -> Parser Char
punct = lexeme . char

keyword :: String -> Parser String
keyword word = lexeme (try (string word <* notFollowedBy (satisfy isAsciiLower)))

identifier, symbol :: Parser Token
identifier = located (takeWhile1P (Just "name") isAsciiLower)
symbol = located (takeWhile1P (Just "operator") (`elem` "<>+*%=?"))

located :: Parser String -> Parser Token
located p = do
    at <- getOffset
    Tok <$> lexeme p <*> pure at

-- Stable output for the second implementation. Offsets are zero-based.
site :: Token -> String
site (Tok word at) = word ++ "@" ++ show at ++ ".." ++ show (at + length word)

instance ShowErrorComponent Problem where
    showErrorComponent (Unknown op) = "unknown " ++ site op
    showErrorComponent (Conflict op old) = "conflict " ++ site op ++ " original " ++ site old
    showErrorComponent (Ambiguous op prev) = "ambiguous " ++ site op ++ " after " ++ site prev

tree :: Expr -> String
tree (Name t) = site t
tree (Group first child past) = "group@" ++ show first ++ ".." ++ show past ++ "(" ++ tree child ++ ")"
tree (Call t args past) = site t ++ "(" ++ intercalate "," (map tree args) ++ ")@" ++ show past
tree (Binary l op (Decl def _) r) =
    "(" ++ tree l ++ " " ++ site op ++ "#" ++ show (start def) ++ " " ++ tree r ++ ")"

render :: Row -> String
render (Define (Decl sym (Fixity assoc rank))) = unwords ["define", site sym, show assoc, show rank]
render (Reuse op (Decl def _)) = "reuse " ++ site op ++ " original " ++ site def
render (Parsed expr) = "tree " ++ tree expr
render (Rejected (FancyError _ problems)) | [ErrorCustom p] <- Set.toList problems =
    "error " ++ showErrorComponent p
render (Rejected (TrivialError at _ expected)) =
    "error at " ++ show at ++ " expected " ++ intercalate ", " (map item (Set.toList expected))
  where
    item (Label labelText) = NE.toList labelText
    item (Tokens bytes) = show (NE.toList bytes)
    item EndOfInput = "end of input"
render (Rejected other) = error (parseErrorTextPretty other)

main :: IO ()
main = getArgs >>= mapM_ run
  where
    run path = do
        input <- readFile path
        when (any (not . isAscii) input) (die "the fixture alphabet is ASCII")
        case runParser source path input of
            Left bundle -> die (errorBundlePretty bundle)
            Right rows -> mapM_ (putStrLn . render) rows
