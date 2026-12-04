{- | Read published table catalogs from PocketBase.

Requests use the public list rule, so only published records are returned.
The @POCKETBASE_URL@ environment variable overrides the configured URL, for
example to point at a local devenv PocketBase.
-}
module PocketBase (
    fetchMedia,
    fetchPublishedRecords,
    parsePage,
    pocketBaseUrl,
) where

import Catalog (publishedId)
import Control.Exception (SomeException, try)
import qualified Data.ByteString.Char8 as BC
import qualified Data.ByteString.Lazy as BL
import Data.Aeson (Value, eitherDecode, withObject)
import Data.Aeson.Types (Parser, parseEither, (.:))
import qualified Data.Text as T
import Data.Text (Text)
import Media (MediaFile (..))
import Network.HTTP.Simple (Response, getResponseBody, getResponseStatusCode, httpLBS, parseRequest, setRequestQueryString)
import System.Environment (lookupEnv)
import qualified SiteConfig as SC

-- | The largest image copied into a static list (provider thumbnails are small).
maxMediaBytes :: Int
maxMediaBytes = 5 * 1024 * 1024

-- | Download one image anonymously, as a signed-out browser would. A failure fails
-- the build for a required file (PocketBase), and only skips an optional one
-- (a provider thumbnail).
fetchMedia :: MediaFile -> IO (Maybe BL.ByteString)
fetchMedia file = do
    result <- try (parseRequest (T.unpack (mfUrl file)) >>= httpLBS) :: IO (Either SomeException (Response BL.ByteString))
    case result of
        Right response
            | getResponseStatusCode response == 200 && BL.length (getResponseBody response) <= fromIntegral maxMediaBytes ->
                pure (Just (getResponseBody response))
        Right response -> failed ("HTTP " <> show (getResponseStatusCode response))
        Left err -> failed (show err)
  where
    failed reason
        | mfRequired file = fail ("could not copy " <> T.unpack (mfUrl file) <> ": " <> reason)
        | otherwise = do
            putStrLn ("Skipping thumbnail " <> T.unpack (mfUrl file) <> ": " <> reason)
            pure Nothing

pocketBaseUrl :: IO String
pocketBaseUrl = do
    override <- lookupEnv "POCKETBASE_URL"
    pure $ case override of
        Just url | not (null url) -> url
        _ -> SC.appPocketbaseUrl SC.defaultLang

-- | Fetch every published catalog record, following PocketBase pagination.
-- Each result is the record id and the raw record JSON.
fetchPublishedRecords :: String -> IO [(Text, Value)]
fetchPublishedRecords base = go 1 []
  where
    go :: Int -> [(Text, Value)] -> IO [(Text, Value)]
    go page acc = do
        (totalPages, records) <- fetchPage base page
        let acc' = acc ++ records
        if page >= totalPages then pure acc' else go (page + 1) acc'

fetchPage :: String -> Int -> IO (Int, [(Text, Value)])
fetchPage base page = do
    request <- parseRequest (base <> "/api/collections/table_catalogs/records")
    let query =
            [ ("filter", Just "status = \"published\"")
            , ("sort", Just "created")
            , ("perPage", Just "200")
            , ("page", Just (BC.pack (show page)))
            ]
        request' = setRequestQueryString query request
    response <- httpLBS request'
    let status = getResponseStatusCode response
    if status /= 200
        then fail ("PocketBase returned HTTP " <> show status <> " for table_catalogs")
        else case eitherDecode (getResponseBody response) >>= parsePage of
            Left err -> fail ("Unexpected PocketBase response: " <> err)
            Right result -> pure result

-- | Decode one PocketBase list response. Any non-published record fails the whole page.
parsePage :: Value -> Either String (Int, [(Text, Value)])
parsePage = parseEither pageParser

pageParser :: Value -> Parser (Int, [(Text, Value)])
pageParser = withObject "PocketBase list" $ \o -> do
    totalPages <- o .: "totalPages"
    records <- o .: "items"
    published <- mapM (\record -> (\cid -> (cid, record)) <$> either fail pure (publishedId record)) records
    pure (totalPages, published)
