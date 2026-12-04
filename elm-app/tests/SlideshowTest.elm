module SlideshowTest exposing (suite)

import Expect
import Slideshow
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Slideshow"
        [ describe "clampIndex"
            [ test "keeps the index inside the slides" <|
                \_ ->
                    Expect.equal [ 0, 2, 0, 0 ] [ Slideshow.clampIndex 3 0, Slideshow.clampIndex 3 9, Slideshow.clampIndex 3 -4, Slideshow.clampIndex 0 5 ]
            ]
        , describe "step and goTo"
            [ test "moves forward and back" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.step 4 1
                        |> Slideshow.step 4 1
                        |> .index
                        |> Expect.equal 2
            , test "never moves past the ends" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.step 3 -1
                        |> .index
                        |> Expect.equal 0
            , test "manual moves pause autoplay" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.togglePlay
                        |> Slideshow.step 3 1
                        |> .playing
                        |> Expect.equal False
            , test "goTo jumps to a dot" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.goTo 5 3
                        |> .index
                        |> Expect.equal 3
            ]
        , describe "tick"
            [ test "wraps from the last slide to the first" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.goTo 3 2
                        |> Slideshow.tick 3
                        |> .index
                        |> Expect.equal 0
            , test "does nothing with a single slide" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.tick 1
                        |> .index
                        |> Expect.equal 0
            ]
        , describe "swipes"
            [ test "a left swipe goes forward" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.touchBegan 200 100
                        |> Slideshow.touchFinished 3 120 105
                        |> .index
                        |> Expect.equal 1
            , test "a right swipe goes back" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.goTo 3 1
                        |> Slideshow.touchBegan 100 100
                        |> Slideshow.touchFinished 3 180 98
                        |> .index
                        |> Expect.equal 0
            , test "a short drag is ignored" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.touchBegan 100 100
                        |> Slideshow.touchFinished 3 130 100
                        |> .index
                        |> Expect.equal 0
            , test "a mostly vertical drag scrolls instead" <|
                \_ ->
                    Slideshow.init
                        |> Slideshow.touchBegan 100 100
                        |> Slideshow.touchFinished 3 160 260
                        |> .index
                        |> Expect.equal 0
            , test "a swipe pauses autoplay and clears the origin" <|
                \_ ->
                    let
                        state =
                            Slideshow.init
                                |> Slideshow.togglePlay
                                |> Slideshow.touchBegan 100 100
                                |> Slideshow.touchFinished 3 40 100
                    in
                    ( state.playing, state.swipeOrigin )
                        |> Expect.equal ( False, Nothing )
            ]
        , describe "keyStep"
            [ test "arrow keys move one slide" <|
                \_ ->
                    [ Slideshow.keyStep "ArrowLeft", Slideshow.keyStep "ArrowRight", Slideshow.keyStep "a" ]
                        |> Expect.equal [ Just -1, Just 1, Nothing ]
            ]
        ]
