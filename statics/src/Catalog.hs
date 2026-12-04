{- | Checks for published table catalog records from PocketBase.

The generator does not decode list contents. Each list page embeds the raw
PocketBase record, and the SPA decodes and validates it with the same rules as
its live data (elm-app/src/Api.elm), so only the publish status and the id are
checked here.
-}
module Catalog (
    isSafeCatalogId,
    publishedId,
    recordUpdated,
) where

import Data.Aeson (Value)
import Data.Aeson.Types (Parser, parseEither, parseMaybe, withObject, (.:?), (.!=))
import Data.Char (isAsciiLower, isDigit)
import Data.Text (Text)
import qualified Data.Text as T

-- | PocketBase record ids are lowercase letters and digits only.
isSafeCatalogId :: Text -> Bool
isSafeCatalogId t = not (T.null t) && T.all (\c -> isAsciiLower c || isDigit c) t

-- | The record's @updated@ time, as PocketBase stores it. The app compares this
-- with the live record to show whether the static page is current.
recordUpdated :: Value -> Text
recordUpdated = maybe "" id . parseMaybe (withObject "record" (\o -> o .:? "updated" .!= ""))

-- | The id of a @table_catalogs@ record, which must be published.
publishedId :: Value -> Either String Text
publishedId = parseEither parser

parser :: Value -> Parser Text
parser = withObject "table_catalogs record" $ \o -> do
    cid <- o .:? "id" .!= ""
    status <- o .:? "status" .!= ""
    if status == ("published" :: Text)
        then pure cid
        else fail ("catalog " ++ T.unpack cid ++ " is not published")
