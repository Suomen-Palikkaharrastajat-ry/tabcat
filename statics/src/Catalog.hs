{- | The published table catalog model, decoded from PocketBase records.

Decoding follows the SPA's rules (elm-app/src/Api.elm, Types.elm): unknown
services are dropped, item URLs and thumbnails must be absolute HTTP(S)
links, and gallery photos are kept only for known slot names.
-}
module Catalog (
    Catalog (..),
    Item (..),
    ItemKind (..),
    Service (..),
    galleryPhotoSlots,
    isSafeCatalogId,
    kindFromText,
    parseCatalog,
    percentEncode,
    safeWebUrl,
    serviceFromText,
    serviceHref,
    serviceName,
) where

import Control.Monad (join)
import Data.Aeson (Value (..))
import Data.Aeson.Key (fromText)
import Data.Aeson.Types (Parser, parseEither, parseMaybe, withObject, (.!=), (.:?))
import qualified Data.ByteString as BS
import Data.Char (isAsciiLower, isAsciiUpper, isControl, isDigit, toUpper)
import Data.List (nub)
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Numeric (showHex)

-- | Item kinds; the default is 'KindSet' like the SPA decoder.
data ItemKind = KindSet | KindAltBuild | KindMoc
    deriving (Eq, Show)

-- | Reference services that the SPA links for every code.
data Service = Lego | Brickset | Bricklink | Rebrickable
    deriving (Eq, Show, Enum, Bounded)

data Item = Item
    { itemTitle :: Text
    , itemKind :: ItemKind
    , itemCodes :: [Text]
    , itemServices :: [Service]
    , itemDescription :: Text
    , itemUrl :: Maybe Text
    , itemImageUrl :: Maybe Text
    , itemPhotos :: [Text]
    -- ^ Selected gallery slot names (@photo_01@ to @photo_10@), in gallery order.
    }
    deriving (Eq, Show)

data Catalog = Catalog
    { catalogId :: Text
    , catalogTitle :: Text
    , catalogSubtitle :: Text
    , catalogContent :: Text
    , catalogCover :: Maybe Text
    -- ^ Protected cover filename, when one is saved.
    , catalogGallery :: [(Text, Text)]
    -- ^ Saved gallery slots as (slot name, filename), in gallery order.
    , catalogItems :: [Item]
    }
    deriving (Eq, Show)

-- | Gallery slot field names, in display order.
galleryPhotoSlots :: [Text]
galleryPhotoSlots = ["photo_" <> pad n | n <- [1 .. 10 :: Int]]
  where
    pad n = T.pack (if n < 10 then '0' : show n else show n)

-- | PocketBase record ids are lowercase letters and digits only.
isSafeCatalogId :: Text -> Bool
isSafeCatalogId t = not (T.null t) && T.all (\c -> isAsciiLower c || isDigit c) t

kindFromText :: Text -> ItemKind
kindFromText kind = case kind of
    "altbuild" -> KindAltBuild
    "moc" -> KindMoc
    _ -> KindSet

serviceFromText :: Text -> Maybe Service
serviceFromText service = case service of
    "lego" -> Just Lego
    "brickset" -> Just Brickset
    "bricklink" -> Just Bricklink
    "rebrickable" -> Just Rebrickable
    _ -> Nothing

-- | Display name of a service, as shown in the SPA.
serviceName :: Service -> Text
serviceName service = case service of
    Lego -> "LEGO.com"
    Brickset -> "Brickset"
    Bricklink -> "BrickLink"
    Rebrickable -> "Rebrickable"

-- | The reference link for one code, matching the SPA's @serviceHref@.
serviceHref :: Service -> Text -> Text
serviceHref service code = case service of
    Lego -> "https://www.lego.com/en-us/search?q=" <> query
    Brickset -> "https://brickset.com/sets/" <> query
    Bricklink -> "https://www.bricklink.com/v2/catalog/catalogitem.page?S=" <> query
    Rebrickable -> "https://rebrickable.com/sets/" <> query <> "/"
  where
    query = percentEncode code

-- | Percent-encode everything except RFC 3986 unreserved characters.
percentEncode :: Text -> Text
percentEncode = T.concatMap encodeChar
  where
    encodeChar c
        | isAsciiUpper c || isAsciiLower c || isDigit c || c `elem` ("-._~" :: String) = T.singleton c
        | otherwise = T.concat ["%" <> hexByte b | b <- BS.unpack (TE.encodeUtf8 (T.singleton c))]
    hexByte b =
        let hex = map toUpper (showHex b "")
         in T.pack (if length hex < 2 then '0' : hex else hex)

-- | Accept only absolute HTTP(S) URLs without control characters or backslashes.
safeWebUrl :: Text -> Maybe Text
safeWebUrl raw
    | T.null url = Nothing
    | T.any isControl url || T.any (== '\\') url = Nothing
    | "https://" `T.isPrefixOf` lower || "http://" `T.isPrefixOf` lower = Just url
    | otherwise = Nothing
  where
    url = T.strip raw
    lower = T.toLower url

-- | Thumbnails are used only over HTTPS.
safeImageUrl :: Text -> Maybe Text
safeImageUrl raw = do
    url <- safeWebUrl raw
    if "https://" `T.isPrefixOf` T.toLower url then Just url else Nothing

-- | Decode a @table_catalogs@ record. Only published records are accepted.
parseCatalog :: Value -> Either String Catalog
parseCatalog = parseEither catalogParser

catalogParser :: Value -> Parser Catalog
catalogParser = withObject "table_catalogs record" $ \o -> do
    cid <- o .:? "id" .!= ""
    status <- o .:? "status" .!= ""
    if status /= ("published" :: Text)
        then fail ("catalog " ++ T.unpack cid ++ " is not published")
        else pure ()
    title <- o .:? "title" .!= ""
    subtitle <- o .:? "description" .!= ""
    content <- o .:? "content" .!= ""
    cover <- nonEmpty <$> (o .:? "photo" .!= "")
    gallery <- mapM (\slot -> (,) slot . nonEmpty <$> (o .:? fromText slot .!= "")) galleryPhotoSlots
    items <- o .:? "items" .!= []
    parsedItems <- mapM itemParser items
    pure
        Catalog
            { catalogId = cid
            , catalogTitle = title
            , catalogSubtitle = subtitle
            , catalogContent = content
            , catalogCover = cover
            , catalogGallery = [(slot, file) | (slot, Just file) <- gallery]
            , catalogItems = parsedItems
            }
  where
    nonEmpty t = if T.null t then Nothing else Just t

itemParser :: Value -> Parser Item
itemParser = withObject "item" $ \o -> do
    title <- o .:? "title" .!= ""
    kind <- o .:? "type" .!= ""
    codes <- o .:? "codes" .!= []
    services <- o .:? "services" .!= []
    description <- o .:? "description" .!= ""
    url <- o .:? "url" .!= ""
    photos <- o .:? "photos" .!= []
    catalog <- o .:? "catalog" .!= Null
    let image = join (parseMaybe (withObject "catalog" (\c -> c .:? "imageUrl")) catalog)
    pure
        Item
            { itemTitle = title
            , itemKind = kindFromText kind
            , itemCodes = filter (not . T.null) (map T.strip codes)
            , itemServices = nub (mapMaybe serviceFromText services)
            , itemDescription = description
            , itemUrl = safeWebUrl url
            , itemImageUrl = image >>= safeImageUrl
            , itemPhotos = [slot | slot <- galleryPhotoSlots, slot `elem` photos]
            }
