module Main (main) where

import qualified Catalog as C
import qualified Media as M
import qualified PocketBase
import Control.Monad (unless)
import Data.Aeson (Value, eitherDecode, encode)
import qualified Data.ByteString.Lazy.Char8 as BLC
import Data.List (isInfixOf)
import qualified Data.Text as T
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

-- A published list with a cover, one gallery photo, an empty slot, and four items:
-- a PocketBase thumbnail, a provider thumbnail, no thumbnail, and an insecure URL.
mediaBase' :: T.Text
mediaBase' = "https://data.palikkaharrastajat.fi"

mediaRecord :: Value
mediaRecord = either error id (eitherDecode (BLC.pack (concat
    [ "{\"id\":\"abc123def456ghi\",\"status\":\"published\",\"photo\":\"cover.webp\",\"photo_01\":\"\",\"photo_03\":\"g3.webp\","
    , "\"items\":["
    , "{\"title\":\"A\",\"catalog\":{\"imageUrl\":\"https://data.palikkaharrastajat.fi/api/files/pbc_1/rec1/set.webp\"}},"
    , "{\"title\":\"B\",\"catalog\":{\"imageUrl\":\"https://images.brickset.com/a/b.jpg?x=1\"}},"
    , "{\"title\":\"C\"},"
    , "{\"title\":\"D\",\"catalog\":{\"imageUrl\":\"http://insecure.example/x.webp\"}}"
    , "]}"])))

mediaFilesOf :: Either String [M.MediaFile]
mediaFilesOf = M.mediaFiles mediaBase' mediaRecord

rewritten :: T.Text
rewritten = T.pack (BLC.unpack (encode (M.rewriteRecord "/lists/abc123def456ghi/media" localPath mediaRecord)))
  where
    localPath "https://data.palikkaharrastajat.fi/api/files/pbc_1/rec1/set.webp" = Just "/lists/abc123def456ghi/media/item-0-set.webp"
    localPath _ = Nothing

checks :: [(String, Bool)]
checks =
    [ ("media finds the cover, the gallery photo and two thumbnails", fmap (map M.mfName) mediaFilesOf == Right ["cover.webp", "g3.webp", "item-0-set.webp", "item-1-b.jpg"])
    , ("empty slots and insecure thumbnails are skipped", fmap length mediaFilesOf == Right 4)
    , ("PocketBase files are required and provider thumbnails are optional", fmap (map M.mfRequired) mediaFilesOf == Right [True, True, True, False])
    , ("cover is fetched from the PocketBase file endpoint", fmap (map M.mfUrl) mediaFilesOf == Right (map (\n -> mediaBase' <> "/api/files/table_catalogs/abc123def456ghi/" <> n) ["cover.webp", "g3.webp"] ++ ["https://data.palikkaharrastajat.fi/api/files/pbc_1/rec1/set.webp", "https://images.brickset.com/a/b.jpg?x=1"]))
    , ("an unsafe photo file name fails the record", either (const True) (const False) (M.mediaFiles mediaBase' (either error id (eitherDecode (BLC.pack "{\"id\":\"abc123def456ghi\",\"photo\":\"../x.webp\"}")))))
    , ("rewritten record names its media directory", "\"mediaBase\":\"/lists/abc123def456ghi/media\"" `isInfixOf` T.unpack rewritten)
    , ("copied thumbnail points at its local file", "\"imageUrl\":\"/lists/abc123def456ghi/media/item-0-set.webp\"" `isInfixOf` T.unpack rewritten)
    , ("thumbnails that were not copied are cleared", T.count "\"imageUrl\":null" rewritten == 2)
    , ("rewritten record has no remote image references", not ("https://" `T.isInfixOf` rewritten) && not ("api/files" `T.isInfixOf` rewritten))
    , ("safe file names are accepted", M.safeFileName "set_910059_1_y47yxoopnz.webp")
    , ("file names with slashes are rejected", not (M.safeFileName "../x.webp"))
    , ("hidden file names are rejected", not (M.safeFileName ".env"))
    , ("file names with spaces are rejected", not (M.safeFileName "a b.webp"))
    , ("empty file names are rejected", not (M.safeFileName ""))
    , ("page with only published records parses", either (const False) ((== 1) . length . snd) (PocketBase.parsePage (pageOf ["{\"id\":\"abc123def456ghi\",\"status\":\"published\"}"])))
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
