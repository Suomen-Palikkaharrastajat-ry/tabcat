{- | The per-list page: the built SPA shell with the list snapshot embedded.

Every published list gets a copy of the Vite-built @index.html@ at
@dist/lists/{id}/index.html@ (the same approach as the planet project's
@dist-assemble@). The record is embedded as JSON in a script element that the
browser entry point reads as a flag. Anonymous visitors see the snapshot; a
signed-in visitor's app also fetches the live record.
-}
module Shell (
    renderShell,
    snapshotElementId,
) where

import Data.Aeson (Value, encode)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Char8 as BSC
import qualified Data.ByteString.Lazy as BL
import qualified Data.ByteString.Lazy.Char8 as BLC

-- | Element id that @elm-app/main.js@ reads the snapshot from.
snapshotElementId :: BS.ByteString
snapshotElementId = "static-list"

{- | Insert the robots meta (when the template lacks one) and the record into
the template's @<head>@. Fails when the template has no @</head>@.
-}
renderShell :: BS.ByteString -> Value -> Either String BL.ByteString
renderShell template record
    | BS.null after = Left "the SPA template has no </head> element"
    | otherwise = Right (BL.fromChunks [before, BL.toStrict injected, after])
  where
    (before, after) = BS.breakSubstring "</head>" template
    injected =
        BL.concat
            [ if BS.isInfixOf "name=\"robots\"" template
                then BL.empty
                else "<meta name=\"robots\" content=\"noindex, nofollow, noarchive\">"
            , "<script id=\"" <> BL.fromStrict snapshotElementId <> "\" type=\"application/json\">"
            , escapeForScript (encode record)
            , "</script>\n"
            ]

{- | JSON text that is safe inside a script element: @<@, @>@ and @&@ become
unicode escapes, which JSON accepts inside strings. JSON has no such characters
outside strings, so the escapes never change the meaning of the document.
-}
escapeForScript :: BL.ByteString -> BL.ByteString
escapeForScript = BLC.concatMap escape
  where
    escape '<' = "\\u003c"
    escape '>' = "\\u003e"
    escape '&' = "\\u0026"
    escape c = BLC.singleton c
