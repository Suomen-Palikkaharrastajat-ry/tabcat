{- | Static HTML for one published table catalog (dist/lists/{id}.html).

Mirrors the published SPA view: list title, subtitle, cover, Markdown content,
then the ordered items with their codes, reference links, description,
reference URL, thumbnail, and selected gallery photos. Markdown goes through
cmark in safe mode, which drops raw HTML and unsafe link destinations.
-}
module CatalogHtml (
    renderCatalogPage,
) where

import qualified CMark
import Catalog (Catalog (..), Item (..), ItemKind (..), percentEncode, serviceHref, serviceName)
import Control.Monad (forM_, unless)
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Lazy as TL
import Text.Blaze.Html.Renderer.Text (renderHtml)
import Text.Blaze.Html5 ((!))
import qualified Text.Blaze.Html5 as H
import qualified Text.Blaze.Html5.Attributes as A
import qualified SiteConfig as SC

-- | Render a catalog page. The first argument is the PocketBase base URL.
renderCatalogPage :: Text -> Catalog -> TL.Text
renderCatalogPage pbBase cat = renderHtml (page pbBase cat)

page :: Text -> Catalog -> H.Html
page pbBase cat = H.docTypeHtml ! A.lang (H.toValue (SC.langCode lang)) $ do
    H.head $ do
        H.meta ! A.charset "utf-8"
        H.meta ! A.name "viewport" ! A.content "width=device-width, initial-scale=1"
        H.meta ! A.name "robots" ! A.content "noindex, nofollow, noarchive"
        H.title (H.toHtml pageTitle)
        H.link ! A.rel "stylesheet" ! A.href "/fonts/outfit.css"
        H.style (H.toHtml pageCss)
    H.body $ H.main ! A.class_ "list" $ do
        H.p ! A.class_ "app-link" $
            H.a ! A.href (H.toValue appLink) $ H.toHtml (SC.staticsOpenInApp lang)
        H.h1 (H.toHtml (catalogTitle cat))
        unless (T.null (catalogSubtitle cat)) $
            H.p ! A.class_ "subtitle" $ H.toHtml (catalogSubtitle cat)
        forM_ (catalogCover cat) $ \file ->
            H.figure ! A.class_ "cover" $
                H.img ! A.src (H.toValue (photoUrl pbBase cat file)) ! A.alt (H.toValue (catalogTitle cat))
        unless (T.null (catalogContent cat)) $
            H.div ! A.class_ "content" $ markdown (catalogContent cat)
        H.ol ! A.class_ "items" $
            mapM_ (renderItem pbBase cat) (catalogItems cat)
  where
    lang = SC.defaultLang
    pageTitle = catalogTitle cat <> " - " <> T.pack (SC.siteTitle lang)
    appLink = T.pack SC.siteUrl <> "/#/" <> catalogId cat

renderItem :: Text -> Catalog -> Item -> H.Html
renderItem pbBase cat item = H.li ! A.class_ "item" $ do
    H.h2 $ do
        H.toHtml (itemTitle item)
        H.span ! A.class_ "kind" $ H.toHtml (kindLabel (itemKind item))
    forM_ (itemImageUrl item) $ \url ->
        H.img ! A.class_ "thumb" ! A.src (H.toValue url) ! A.alt ""
    unless (null (itemCodes item)) $ do
        H.p ! A.class_ "codes-label" $ H.toHtml (SC.staticsCodesLabel lang)
        H.ul ! A.class_ "codes" $
            forM_ (itemCodes item) $ \code ->
                H.li $ do
                    H.span ! A.class_ "code" $ H.toHtml code
                    forM_ (itemServices item) $ \service -> do
                        H.toHtml (" " :: Text)
                        H.a
                            ! A.href (H.toValue (serviceHref service code))
                            ! A.rel "noopener noreferrer"
                            ! A.target "_blank"
                            $ H.toHtml (serviceName service)
    unless (T.null (itemDescription item)) $
        H.div ! A.class_ "description" $ markdown (itemDescription item)
    let photos = mapMaybe (\slot -> (,) slot <$> lookup slot (catalogGallery cat)) (itemPhotos item)
    unless (null photos) $
        H.div ! A.class_ "gallery" $
            forM_ photos $ \(_, file) ->
                H.img ! A.src (H.toValue (photoUrl pbBase cat file)) ! A.alt ""
    forM_ (itemUrl item) $ \url ->
        H.p $
            H.a
                ! A.href (H.toValue url)
                ! A.rel "noopener noreferrer"
                ! A.target "_blank"
                $ H.toHtml (SC.staticsReadMore lang)
  where
    lang = SC.defaultLang

kindLabel :: ItemKind -> Text
kindLabel kind = T.pack $ case kind of
    KindSet -> SC.staticsKindSet lang
    KindAltBuild -> SC.staticsKindAltbuild lang
    KindMoc -> SC.staticsKindMoc lang
  where
    lang = SC.defaultLang

-- | Public PocketBase file URL, as the SPA builds it for published lists.
photoUrl :: Text -> Catalog -> Text -> Text
photoUrl pbBase cat file =
    pbBase <> "/api/files/table_catalogs/" <> percentEncode (catalogId cat) <> "/" <> percentEncode file

-- | Markdown to HTML with raw HTML and unsafe link destinations removed.
markdown :: Text -> H.Html
markdown = H.preEscapedToMarkup . CMark.commonmarkToHtml [CMark.optSafe]

pageCss :: Text
pageCss =
    T.unlines
        [ "body { font-family: 'Outfit', Arial, sans-serif; line-height: 1.5; margin: 0 auto; max-width: 48rem; padding: 1rem; }"
        , ".app-link { font-size: 0.9em; }"
        , "h1 { margin-bottom: 0.25em; }"
        , ".subtitle { margin-top: 0; font-size: 1.1em; }"
        , ".cover img { max-width: 100%; height: auto; }"
        , ".items { padding-left: 0; list-style: none; }"
        , ".item { margin: 0 0 2rem 0; clear: both; }"
        , ".item h2 { margin-bottom: 0.25em; }"
        , ".kind { font-size: 0.8em; font-weight: normal; margin-left: 0.5em; opacity: 0.8; }"
        , ".thumb { float: right; max-width: 128px; height: auto; margin: 0 0 1rem 1rem; }"
        , ".codes { list-style: none; padding-left: 0; }"
        , ".code { font-weight: bold; }"
        , ".gallery img { max-width: 100%; height: auto; margin-top: 0.5rem; }"
        , "@media print { .app-link { display: none; } }"
        ]
