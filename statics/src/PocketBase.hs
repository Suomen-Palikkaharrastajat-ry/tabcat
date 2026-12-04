{- | Read published table catalogs from PocketBase.

Requests use the public list rule, so only published records are returned.
The @POCKETBASE_URL@ environment variable overrides the configured URL, for
example to point at a local devenv PocketBase.
-}
module PocketBase (
    fetchPublishedCatalogs,
    pocketBaseUrl,
) where

import Catalog (Catalog, parseCatalog)
import qualified Data.ByteString.Char8 as BC
import Data.Aeson (Value, eitherDecode, withObject)
import Data.Aeson.Types (Parser, parseEither, (.:))
import Network.HTTP.Simple (getResponseBody, getResponseStatusCode, httpLBS, parseRequest, setRequestQueryString)
import System.Environment (lookupEnv)
import qualified SiteConfig as SC

pocketBaseUrl :: IO String
pocketBaseUrl = do
    override <- lookupEnv "POCKETBASE_URL"
    pure $ case override of
        Just url | not (null url) -> url
        _ -> SC.appPocketbaseUrl SC.defaultLang

-- | Fetch every published catalog, following PocketBase pagination.
fetchPublishedCatalogs :: String -> IO [Catalog]
fetchPublishedCatalogs base = go 1 []
  where
    go :: Int -> [Catalog] -> IO [Catalog]
    go page acc = do
        (totalPages, catalogs) <- fetchPage base page
        let acc' = acc ++ catalogs
        if page >= totalPages then pure acc' else go (page + 1) acc'

fetchPage :: String -> Int -> IO (Int, [Catalog])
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
        else case eitherDecode (getResponseBody response) >>= parseEither pageParser of
            Left err -> fail ("Unexpected PocketBase response: " <> err)
            Right result -> pure result

pageParser :: Value -> Parser (Int, [Catalog])
pageParser = withObject "PocketBase list" $ \o -> do
    totalPages <- o .: "totalPages"
    records <- o .: "items"
    catalogs <- mapM (either fail pure . parseCatalog) records
    pure (totalPages, catalogs)
