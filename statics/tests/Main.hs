module Main (main) where

import qualified Catalog as C
import Control.Monad (unless)
import Data.Aeson (Value, eitherDecode)
import qualified Data.ByteString.Lazy.Char8 as BLC
import System.Exit (exitFailure)

record :: String -> String -> Either String Value
record cid status = eitherDecode (BLC.pack ("{\"id\":\"" ++ cid ++ "\",\"status\":\"" ++ status ++ "\",\"title\":\"Testi\"}"))

checks :: [(String, Bool)]
checks =
    [ ("published record yields its id", fmap C.publishedId (record "abc123def456ghi" "published") == Right (Right "abc123def456ghi"))
    , ("draft record is rejected", either (const False) (either (const True) (const False) . C.publishedId) (record "abc123def456ghi" "draft"))
    , ("archived record is rejected", either (const False) (either (const True) (const False) . C.publishedId) (record "abc123def456ghi" "archived"))
    , ("catalog id check accepts record ids", C.isSafeCatalogId "abc123def456ghi")
    , ("catalog id check rejects paths", not (C.isSafeCatalogId "../x"))
    , ("catalog id check rejects empty ids", not (C.isSafeCatalogId ""))
    ]

main :: IO ()
main = do
    let failures = [name | (name, ok) <- checks, not ok]
    mapM_ (putStrLn . ("FAIL: " ++)) failures
    putStrLn (show (length checks - length failures) ++ "/" ++ show (length checks) ++ " checks passed")
    unless (null failures) exitFailure
