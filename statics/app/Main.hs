module Main (main) where

import qualified Catalog
import qualified Media
import qualified PocketBase

import Control.Exception (SomeException, try)
import Control.Monad (forM, forM_, unless)
import Data.Aeson (encode, object, (.=))
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as BL
import Data.List (partition)
import qualified Data.Text as T
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, removeDirectoryRecursive)
import System.Exit (ExitCode (..), exitWith)
import System.Environment (lookupEnv)
import System.FilePath ((</>))

-- | The Vite-built SPA entry page that every list shell is copied from.
templatePath :: FilePath
templatePath = "dist/index.html"

-- | One directory per list: @index.html@ (the SPA shell) and @list.json@ (the
-- public record that signed-out visitors read). Served as @/lists/{id}/@.
outputDir :: FilePath
outputDir = "dist/lists"

-- | Write the shell and the static record for every published catalog.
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
    -- Drop lists that are no longer published, so stale pages cannot outlive their records.
    exists <- doesDirectoryExist outputDir
    if exists then removeDirectoryRecursive outputDir else pure ()
    let (valid, invalid) = partition (Catalog.isSafeCatalogId . fst) records
    forM_ invalid $ \(cid, _) ->
        putStrLn ("Skipping catalog with an unexpected id: " ++ T.unpack cid)
    -- The commit is set by CI (GITHUB_SHA); a local build reports "local".
    commit <- maybe "local" id <$> lookupEnv "GITHUB_SHA"
    forM_ valid $ \(cid, record) -> do
        let dir = outputDir </> T.unpack cid
            mediaDir = dir </> "media"
            mediaBase = Media.listMediaBase cid
        createDirectoryIfMissing True dir
        -- Copy every image the list shows, so signed-out pages load nothing from PocketBase or a provider.
        files <- either fail pure (Media.mediaFiles (T.pack base) record)
        copied <- forM files $ \file -> (,) file <$> PocketBase.fetchMedia file
        let present = [(file, body) | (file, Just body) <- copied]
            paths = [(Media.mfUrl file, mediaBase <> "/" <> Media.mfName file) | (file, _) <- present]
        unless (null present) $ createDirectoryIfMissing True mediaDir
        forM_ present $ \(file, body) -> BL.writeFile (mediaDir </> T.unpack (Media.mfName file)) body
        BS.writeFile (dir </> "index.html") template
        BL.writeFile (dir </> "list.json") (encode (Media.rewriteRecord mediaBase (`lookup` paths) record))
        BL.writeFile (dir </> "build.json") (encode (object ["updated" .= Catalog.recordUpdated record, "commit" .= commit]))
    putStrLn ("Wrote " ++ show (length valid) ++ " lists to " ++ outputDir ++ "/")
