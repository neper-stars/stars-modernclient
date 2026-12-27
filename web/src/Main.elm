module Main exposing (main)

import Bridge exposing (RequestId)
import Browser
import Html exposing (Html, button, div, h1, main_, p, text)
import Html.Attributes exposing (attribute, class, disabled)
import Html.Events exposing (onClick)
import Turn exposing (Turn)


main : Program () Model Msg
main =
    Browser.element
        { init = \() -> ( { lastRequest = Bridge.first, state = NothingLoaded }, Cmd.none )
        , update = update
        , subscriptions = \_ -> Bridge.responses GotTurn GotInvalidAnswer
        , view = view
        }


type alias Model =
    { lastRequest : RequestId
    , state : State
    }


type State
    = NothingLoaded
    | Loading
    | Loaded Turn
    | Failed String


type Msg
    = OpenTurn
    | GotTurn RequestId (Result Bridge.Error Turn)
    | GotInvalidAnswer String


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        OpenTurn ->
            let
                id =
                    Bridge.next model.lastRequest
            in
            ( { model | lastRequest = id, state = Loading }, Bridge.loadTurn id )

        GotTurn id result ->
            if id /= model.lastRequest then
                ( model, Cmd.none )

            else
                case result of
                    Ok turn ->
                        ( { model | state = Loaded turn }, Cmd.none )

                    Err error ->
                        if error.code == "cancelled" then
                            ( { model | state = NothingLoaded }, Cmd.none )

                        else
                            ( { model | state = Failed error.message }, Cmd.none )

        GotInvalidAnswer message ->
            ( { model | state = Failed message }, Cmd.none )


view : Model -> Html Msg
view model =
    main_ [ class "min-h-screen bg-base-100 text-base-content p-8" ]
        [ div [ class "mx-auto max-w-xl flex flex-col gap-4" ]
            [ h1 [ class "text-2xl font-bold" ] [ text "Stars!" ]
            , button
                [ class "btn btn-primary self-start"
                , onClick OpenTurn
                , disabled (model.state == Loading)
                ]
                [ text "Open a turn" ]
            , viewState model.state
            ]
        ]


viewState : State -> Html Msg
viewState state =
    case state of
        NothingLoaded ->
            p [ class "opacity-70" ] [ text "Choose the map (.xy) and the turn (.m1 to .m16) of a game." ]

        Loading ->
            p [ class "opacity-70" ] [ text "Reading the turn…" ]

        Failed message ->
            p [ class "alert alert-error", attribute "role" "alert" ] [ text message ]

        Loaded turn ->
            div [ class "card bg-base-200" ]
                [ div [ class "card-body" ]
                    [ p [ class "card-title" ] [ text (turn.game ++ ", year " ++ String.fromInt turn.year) ]
                    , p [] [ text ("Player " ++ String.fromInt (turn.player + 1)) ]
                    , p [] [ text (count (List.length turn.planets) "planet" ++ ", " ++ count (ownPlanets turn) "own planet") ]
                    , p [] [ text (count (List.length turn.fleets) "fleet") ]
                    ]
                ]


ownPlanets : Turn -> Int
ownPlanets turn =
    turn.planets
        |> List.filter (\planet -> planet.owner == Just turn.player)
        |> List.length


count : Int -> String -> String
count number name =
    String.fromInt number
        ++ " "
        ++ name
        ++ (if number == 1 then
                ""

            else
                "s"
           )
