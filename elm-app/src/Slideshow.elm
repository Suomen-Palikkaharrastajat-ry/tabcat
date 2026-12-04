module Slideshow exposing
    ( State
    , autoplayIntervalMs
    , clampIndex
    , goTo
    , init
    , keyStep
    , step
    , tick
    , togglePlay
    , touchBegan
    , touchFinished
    )

{-| Slide position, autoplay, and swipe state for a published list's slideshow.

Every manual move (buttons, dots, arrow keys, or a swipe) pauses autoplay, so a
visitor who starts reading is not moved on by the timer.

-}


type alias State =
    { index : Int
    , playing : Bool
    , swipeOrigin : Maybe ( Float, Float )
    }


init : State
init =
    { index = 0
    , playing = False
    , swipeOrigin = Nothing
    }


autoplayIntervalMs : Float
autoplayIntervalMs =
    6000


{-| Horizontal distance, in CSS pixels, that counts as a swipe.
-}
swipeDistance : Float
swipeDistance =
    50


clampIndex : Int -> Int -> Int
clampIndex count index =
    max 0 (min (count - 1) index)


goTo : Int -> Int -> State -> State
goTo count target state =
    { state | index = clampIndex count target, playing = False }


step : Int -> Int -> State -> State
step count delta state =
    goTo count (clampIndex count state.index + delta) state


{-| Advance one slide for autoplay, wrapping from the last slide to the first.
-}
tick : Int -> State -> State
tick count state =
    if count <= 1 then
        state

    else
        { state | index = modBy count (clampIndex count state.index + 1) }


togglePlay : State -> State
togglePlay state =
    { state | playing = not state.playing }


touchBegan : Float -> Float -> State -> State
touchBegan x y state =
    { state | swipeOrigin = Just ( x, y ) }


{-| Finish a touch. A mostly horizontal drag of at least 'swipeDistance' moves
one slide: left to go forward, right to go back. Vertical scrolling is left
alone.
-}
touchFinished : Int -> Float -> Float -> State -> State
touchFinished count x y state =
    case state.swipeOrigin of
        Nothing ->
            state

        Just ( startX, startY ) ->
            let
                dx =
                    x - startX

                dy =
                    y - startY

                cleared =
                    { state | swipeOrigin = Nothing }
            in
            if abs dx >= swipeDistance && abs dx > abs dy * 1.5 then
                step count
                    (if dx < 0 then
                        1

                     else
                        -1
                    )
                    cleared

            else
                cleared


{-| The move for an arrow key, if it is one.
-}
keyStep : String -> Maybe Int
keyStep key =
    case key of
        "ArrowLeft" ->
            Just -1

        "ArrowRight" ->
            Just 1

        _ ->
            Nothing
