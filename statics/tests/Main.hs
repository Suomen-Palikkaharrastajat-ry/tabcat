module Main (main) where

import qualified Catalog as C
import qualified CatalogHtml
import Control.Monad (unless)
import Data.Aeson (eitherDecode)
import qualified Data.ByteString.Lazy.Char8 as BLC
import qualified Data.Text as T
import qualified Data.Text.Lazy as TL
import System.Exit (exitFailure)

sampleRecord :: String
sampleRecord =
    "{\"id\":\"abc123def456ghi\",\"title\":\"Testi\",\"description\":\"Alaotsikko\","
        ++ "\"content\":\"**lihava**\",\"status\":\"published\",\"photo\":\"cover.webp\","
        ++ "\"photo_01\":\"g1.webp\",\"photo_02\":\"\","
        ++ "\"items\":[{\"title\":\"Falcon\",\"codes\":[\"75192-1\",\" \"],\"type\":\"set\","
        ++ "\"services\":[\"lego\",\"bogus\",\"rebrickable\"],"
        ++ "\"description\":\"<script>x</script>*teksti*\",\"url\":\"https://example.com/a\","
        ++ "\"photos\":[\"photo_01\",\"photo_02\",\"photo_05\"],"
        ++ "\"catalog\":{\"imageUrl\":\"https://images.example.org/x.webp\"}}]}"

parsed :: Either String C.Catalog
parsed = eitherDecode (BLC.pack sampleRecord) >>= C.parseCatalog

checks :: [(String, Bool)]
checks =
    [ ("record decodes", either (const False) (const True) parsed)
    , ("item codes drop blanks", fmap (map C.itemCodes . C.catalogItems) parsed == Right [["75192-1"]])
    , ("unknown services dropped", fmap (map C.itemServices . C.catalogItems) parsed == Right [[C.Lego, C.Rebrickable]])
    , ("gallery keeps only filled slots", fmap C.catalogGallery parsed == Right [("photo_01", "g1.webp")])
    , ("https thumbnail kept", fmap (map C.itemImageUrl . C.catalogItems) parsed == Right [Just "https://images.example.org/x.webp"])
    , ("html page renders", rendered /= Nothing)
    , ("page is noindex", containsRendered "noindex, nofollow, noarchive")
    , ("raw html is removed", not (containsRendered "<script"))
    , ("gallery file is linked", containsRendered "/api/files/table_catalogs/abc123def456ghi/g1.webp")
    , ("cover file is linked", containsRendered "cover.webp")
    , ("safe web url accepts https", C.safeWebUrl "https://a.example/b" == Just "https://a.example/b")
    , ("safe web url rejects javascript", C.safeWebUrl "javascript:alert(1)" == Nothing)
    , ("safe web url rejects backslash", C.safeWebUrl "https://a\\b" == Nothing)
    , ("rebrickable href", C.serviceHref C.Rebrickable "75192-1" == "https://rebrickable.com/sets/75192-1/")
    , ("percent encoding", C.percentEncode "a b/\233" == "a%20b%2F%C3%A9")
    , ("catalog id check accepts record ids", C.isSafeCatalogId "abc123def456ghi")
    , ("catalog id check rejects paths", not (C.isSafeCatalogId "../x"))
    ]
  where
    rendered = either (const Nothing) (Just . CatalogHtml.renderCatalogPage (T.pack "https://data.example")) parsed
    containsRendered needle = maybe False (TL.isInfixOf (TL.pack needle)) rendered

main :: IO ()
main = do
    let failures = [name | (name, ok) <- checks, not ok]
    mapM_ (putStrLn . ("FAIL: " ++)) failures
    putStrLn (show (length checks - length failures) ++ "/" ++ show (length checks) ++ " checks passed")
    unless (null failures) exitFailure
