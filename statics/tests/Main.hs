module Main (main) where

import qualified Catalog
import Control.Monad (unless)
import Data.Aeson (Value, eitherDecode)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import qualified Data.ByteString.Char8 as BSC
import qualified Data.ByteString.Lazy.Char8 as BLC
import Shell (renderShell)
import System.Exit (exitFailure)

sampleRecord :: Value
sampleRecord = either error id (eitherDecode (BLC.pack json))
  where
    json =
        "{\"id\":\"abc123def456ghi\",\"title\":\"Testi </script><b>\",\"status\":\"published\","
            ++ "\"items\":[{\"title\":\"Falcon\",\"codes\":[\"75192-1\"],\"type\":\"set\","
            ++ "\"description\":\"Tulossa &amp; <!-- kommentti -->\"}]}"

draftRecord :: Value
draftRecord = either error id (eitherDecode (BLC.pack "{\"id\":\"abc123def456ghi\",\"status\":\"draft\"}"))

template :: BS.ByteString
template =
    BSC.pack
        "<!doctype html><html><head><meta charset=\"utf-8\"><title>Sivu</title></head><body><div id=\"app\"></div></body></html>"

rendered :: Maybe BS.ByteString
rendered = either (const Nothing) (Just . BL.toStrict) (renderShell template sampleRecord)

contains :: String -> Bool
contains needle = maybe False (BS.isInfixOf (BSC.pack needle)) rendered

checks :: [(String, Bool)]
checks =
    [ ("published record yields its id", Catalog.publishedId sampleRecord == Right "abc123def456ghi")
    , ("draft record is rejected", either (const True) (const False) (Catalog.publishedId draftRecord))
    , ("catalog id check accepts record ids", Catalog.isSafeCatalogId "abc123def456ghi")
    , ("catalog id check rejects paths", not (Catalog.isSafeCatalogId "../x"))
    , ("shell renders", rendered /= Nothing)
    , ("shell keeps the SPA mount point", contains "<div id=\"app\"></div>")
    , ("shell keeps the original title", contains "<title>Sivu</title>")
    , ("snapshot script is in the head", contains "<script id=\"static-list\" type=\"application/json\">")
    , ("snapshot script comes before </head>", maybe False (BS.isInfixOf (BSC.pack "<script id=") . fst . BS.breakSubstring (BSC.pack "</head>")) rendered)
    , ("robots meta is added when missing", contains "<meta name=\"robots\" content=\"noindex, nofollow, noarchive\">")
    , ("closing script in data is escaped", not (contains "</script><b>"))
    , ("angle brackets are escaped in the snapshot", contains "\\u003c/script\\u003e\\u003cb\\u003e")
    , ("ampersands are escaped in the snapshot", contains "Tulossa \\u0026amp; \\u003c!-- kommentti --\\u003e")
    , ("snapshot keeps the id", contains "\"id\":\"abc123def456ghi\"")
    , ("template without head is rejected", either (const True) (const False) (renderShell (BSC.pack "<body></body>") sampleRecord))
    , ("existing robots meta is not duplicated", let withRobots = BSC.pack "<html><head><meta name=\"robots\" content=\"noindex\"></head></html>" in
        either (const False) (\out -> occurrences (BSC.pack "name=\"robots\"") (BL.toStrict out) == 1) (renderShell withRobots sampleRecord))
    ]

occurrences :: BS.ByteString -> BS.ByteString -> Int
occurrences needle haystack =
    let (_, rest) = BS.breakSubstring needle haystack
     in if BS.null rest then 0 else 1 + occurrences needle (BS.drop (BS.length needle) rest)

main :: IO ()
main = do
    let failures = [name | (name, ok) <- checks, not ok]
    mapM_ (putStrLn . ("FAIL: " ++)) failures
    putStrLn (show (length checks - length failures) ++ "/" ++ show (length checks) ++ " checks passed")
    unless (null failures) exitFailure
