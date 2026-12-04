module Main (main) where

import qualified Catalog
import qualified CatalogHtml
import qualified PocketBase

import Control.Exception (SomeException, try)
import Control.Monad (forM_)
import qualified Data.ByteString.Lazy as BL
import Data.List (partition)
import qualified Data.Text as T
import qualified Data.Text.Lazy.Encoding as TLE
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import System.Directory (createDirectoryIfMissing)
import System.Exit (ExitCode (..), exitWith)
import System.FilePath ((</>))

-- | Directory of generated list pages, served as @/lists/{id}.html@.
outputDir :: FilePath
outputDir = "dist/lists"

-- | Fetch published catalogs and write one static page per list.
main :: IO ()
main = do
    setLocaleEncoding utf8
    result <- try run :: IO (Either SomeException ())
    case result of
        Left err -> do
            putStrLn ("Error: " ++ show err)
            exitWith (ExitFailure 1)
        Right () -> putStrLn "Done."

run :: IO ()
run = do
    base <- PocketBase.pocketBaseUrl
    putStrLn ("Fetching published catalogs from " ++ base ++ " ...")
    catalogs <- PocketBase.fetchPublishedCatalogs base
    let (valid, invalid) = partition (Catalog.isSafeCatalogId . Catalog.catalogId) catalogs
    forM_ invalid $ \c ->
        putStrLn ("Skipping catalog with an unexpected id: " ++ T.unpack (Catalog.catalogId c))
    createDirectoryIfMissing True outputDir
    forM_ valid $ \c -> do
        let path = outputDir </> T.unpack (Catalog.catalogId c) ++ ".html"
        BL.writeFile path (TLE.encodeUtf8 (CatalogHtml.renderCatalogPage (T.pack base) c))
    putStrLn ("Wrote " ++ show (length valid) ++ " list pages to " ++ outputDir ++ "/")
