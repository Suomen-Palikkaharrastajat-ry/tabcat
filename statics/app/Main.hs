module Main (main) where

import qualified Catalog
import qualified PocketBase
import qualified Shell

import Control.Exception (SomeException, try)
import Control.Monad (forM_, unless)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.List (partition)
import qualified Data.Text as T
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import System.Directory (createDirectoryIfMissing, doesFileExist)
import System.Exit (ExitCode (..), exitWith)
import System.FilePath ((</>))

-- | The Vite-built SPA entry page that every list page is copied from.
templatePath :: FilePath
templatePath = "dist/index.html"

-- | Directory of generated list pages, served as @/lists/{id}/@.
outputDir :: FilePath
outputDir = "dist/lists"

-- | Write one list shell per published catalog.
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
    hasTemplate <- doesFileExist templatePath
    unless hasTemplate $ fail (templatePath ++ " is missing; run make elm-build first")
    template <- BS.readFile templatePath
    base <- PocketBase.pocketBaseUrl
    putStrLn ("Fetching published catalogs from " ++ base ++ " ...")
    records <- PocketBase.fetchPublishedRecords base
    let (valid, invalid) = partition (Catalog.isSafeCatalogId . fst) records
    forM_ invalid $ \(cid, _) ->
        putStrLn ("Skipping catalog with an unexpected id: " ++ T.unpack cid)
    forM_ valid $ \(cid, record) -> do
        let dir = outputDir </> T.unpack cid
        createDirectoryIfMissing True dir
        case Shell.renderShell template record of
            Left err -> fail (T.unpack cid ++ ": " ++ err)
            Right html -> BL.writeFile (dir </> "index.html") html
    putStrLn ("Wrote " ++ show (length valid) ++ " list pages to " ++ outputDir ++ "/")
