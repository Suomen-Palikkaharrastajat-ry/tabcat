module Main (main) where

import qualified Catalog as C
import qualified PocketBase
import Control.Monad (unless)
import Data.Aeson (Value, eitherDecode)
import qualified Data.ByteString.Lazy.Char8 as BLC
import System.Exit (exitFailure)

record :: String -> String -> Either String Value
record cid status = eitherDecode (BLC.pack ("{\"id\":\"" ++ cid ++ "\",\"status\":\"" ++ status ++ "\",\"title\":\"Testi\"}"))

pageOf :: [String] -> Value
pageOf records = either error id (eitherDecode (BLC.pack ("{\"page\":1,\"totalPages\":1,\"items\":[" ++ concatWith records ++ "]}")))
  where
    concatWith [] = ""
    concatWith [x] = x
    concatWith (x : xs) = x ++ "," ++ concatWith xs

updatedRecord :: Either String Value
updatedRecord = eitherDecode (BLC.pack "{\"id\":\"abc123def456ghi\",\"status\":\"published\",\"updated\":\"2026-12-01 10:00:00.000Z\"}")

checks :: [(String, Bool)]
checks =
    [ ("page with only published records parses", either (const False) ((== 1) . length . snd) (PocketBase.parsePage (pageOf ["{\"id\":\"abc123def456ghi\",\"status\":\"published\"}"])))
    , ("a draft in a page fails the whole page", either (const True) (const False) (PocketBase.parsePage (pageOf ["{\"id\":\"abc123def456ghi\",\"status\":\"published\"}", "{\"id\":\"zzz999\",\"status\":\"draft\"}"])))
    , ("published record yields its id", fmap C.publishedId (record "abc123def456ghi" "published") == Right (Right "abc123def456ghi"))
    , ("draft record is rejected", either (const False) (either (const True) (const False) . C.publishedId) (record "abc123def456ghi" "draft"))
    , ("archived record is rejected", either (const False) (either (const True) (const False) . C.publishedId) (record "abc123def456ghi" "archived"))
    , ("catalog id check accepts record ids", C.isSafeCatalogId "abc123def456ghi")
    , ("catalog id check rejects paths", not (C.isSafeCatalogId "../x"))
    , ("catalog id check rejects empty ids", not (C.isSafeCatalogId ""))
    , ("record time is read from updated", fmap C.recordUpdated (updatedRecord) == Right "2026-12-01 10:00:00.000Z")
    , ("record time is empty when absent", C.recordUpdated (either error id (eitherDecode (BLC.pack "{\"id\":\"abc123def456ghi\"}"))) == "")
    ]

main :: IO ()
main = do
    let failures = [name | (name, ok) <- checks, not ok]
    mapM_ (putStrLn . ("FAIL: " ++)) failures
    putStrLn (show (length checks - length failures) ++ "/" ++ show (length checks) ++ " checks passed")
    unless (null failures) exitFailure
