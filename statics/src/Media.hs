{- | Images that a published list references, and their same-origin rewrite.

Signed-out visitors must not request images from PocketBase or a set provider,
so the generator copies every referenced image into the list's directory
(@dist/lists/{id}/media/@) and rewrites the references to that directory. The
record keeps its PocketBase shape, except for the added @mediaBase@ field and the
rewritten thumbnail URLs.

Cover and gallery photos are PocketBase files and are required: a failed download
fails the build. Set thumbnails copied from a provider are optional: a failed
download drops that thumbnail rather than blocking the whole deploy.
-}
module Media (
    MediaFile (..),
    listMediaBase,
    mediaFiles,
    pocketBaseFileUrl,
    rewriteRecord,
    safeFileName,
) where

import Data.Aeson (Value (..))
import Data.Aeson.Key (Key)
import qualified Data.Aeson.Key as K
import qualified Data.Aeson.KeyMap as KM
import Data.Aeson.Types (Parser, parseEither, withObject, (.!=), (.:?))
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.List (nub)
import Data.Maybe (catMaybes)
import Data.Text (Text)
import qualified Data.Text as T

-- | One image to copy. 'mfName' is the file name inside the list's media directory.
data MediaFile = MediaFile
    { mfUrl :: Text
    , mfName :: Text
    , mfRequired :: Bool
    }
    deriving (Eq, Show)

-- | The path a list's media is served from, relative to the site root.
listMediaBase :: Text -> Text
listMediaBase cid = "/lists/" <> cid <> "/media"

-- | The URL of a file in a PocketBase record.
pocketBaseFileUrl :: Text -> Text -> Text -> Text -> Text
pocketBaseFileUrl base collection recordId filename =
    base <> "/api/files/" <> collection <> "/" <> recordId <> "/" <> filename

-- | Cover and gallery slots of @table_catalogs@.
photoSlots :: [Text]
photoSlots = "photo" : ["photo_" <> T.justifyRight 2 '0' (T.pack (show n)) | n <- [1 .. 10 :: Int]]

-- | Every image a record references: cover and gallery files, then the thumbnail
-- of each item that has one. @base@ is the PocketBase URL the record came from.
mediaFiles :: Text -> Value -> Either String [MediaFile]
mediaFiles base = parseEither (withObject "record" parser)
  where
    parser o = do
        cid <- o .:? "id" .!= ""
        photos <- mapM (\slot -> (o .:? K.fromText slot) >>= photoFile base cid) photoSlots
        items <- o .:? "items" .!= ([] :: [Value])
        pure (nub (catMaybes photos ++ catMaybes (map (thumbFile base) (zip [0 ..] items))))

-- | A cover or gallery slot. Empty slots have no file.
photoFile :: Text -> Text -> Maybe Text -> Parser (Maybe MediaFile)
photoFile _ _ Nothing = pure Nothing
photoFile base cid (Just filename)
    | T.null (T.strip filename) = pure Nothing
    | not (safeFileName filename) = fail ("unsafe photo file name: " <> T.unpack filename)
    | otherwise = pure (Just (MediaFile (pocketBaseFileUrl base "table_catalogs" cid filename) filename True))

-- | The thumbnail of one item (by index), if it has an https image URL.
thumbFile :: Text -> (Int, Value) -> Maybe MediaFile
thumbFile base (index, item) = do
    url <- thumbUrl item
    if isHttps url
        then Just (MediaFile url (thumbName index url) (isPocketBase base url))
        else Nothing

-- | The @catalog.imageUrl@ of an item, when it is a string.
thumbUrl :: Value -> Maybe Text
thumbUrl (Object item) = do
    Object catalog <- KM.lookup "catalog" item
    String url <- KM.lookup imageKey catalog
    pure url
thumbUrl _ = Nothing

-- | Rewrite a record for the static page: add @mediaBase@ and point each item's
-- thumbnail at its copy. @localPath@ gives the path of a copied thumbnail, or
-- 'Nothing' when it was not copied, which clears the thumbnail.
rewriteRecord :: Text -> (Text -> Maybe Text) -> Value -> Value
rewriteRecord mediaBase localPath (Object record) =
    Object (KM.insert "mediaBase" (String mediaBase) (adjustKey "items" rewriteItems record))
  where
    rewriteItems (Array items) = Array (fmap rewriteItem items)
    rewriteItems other = other
    rewriteItem (Object item) = Object (adjustKey "catalog" rewriteCatalog item)
    rewriteItem other = other
    rewriteCatalog (Object catalog) = Object (adjustKey imageKey rewriteThumb catalog)
    rewriteCatalog other = other
    rewriteThumb (String url) = maybe Null String (localPath url)
    rewriteThumb other = other
rewriteRecord _ _ other = other

imageKey :: Key
imageKey = "imageUrl"

-- | Apply a function to the value under a key, when the key is present.
adjustKey :: Key -> (Value -> Value) -> KM.KeyMap Value -> KM.KeyMap Value
adjustKey key f object = maybe object (\value -> KM.insert key (f value) object) (KM.lookup key object)

-- | A thumbnail's file name in the media directory: its index in the list plus
-- its own file name when that is safe.
thumbName :: Int -> Text -> Text
thumbName index url
    | safeFileName name = "item-" <> T.pack (show index) <> "-" <> name
    | otherwise = "item-" <> T.pack (show index) <> ".img"
  where
    name = T.takeWhileEnd (/= '/') (T.takeWhile (/= '?') url)

isHttps :: Text -> Bool
isHttps = T.isPrefixOf "https://"

isPocketBase :: Text -> Text -> Bool
isPocketBase base url = T.isPrefixOf (base <> "/api/files/") url

-- | Names that are safe to write under the media directory: ASCII letters,
-- digits, dots, dashes and underscores, not starting with a dot, at most 120 characters.
safeFileName :: Text -> Bool
safeFileName name =
    not (T.null name)
        && T.length name <= 120
        && T.head name /= '.'
        && T.all allowed name
  where
    allowed c = isAsciiLower c || isAsciiUpper c || isDigit c || c `elem` ("._-" :: String)
