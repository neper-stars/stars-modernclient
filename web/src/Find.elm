module Find exposing (State, init, search, view)

{-| "Find Planet or Fleet" (FindDlg and FSelectSz in scan.c of the original).
-}

import Dialog
import Html exposing (Html, form, input, label, p, text)
import Html.Attributes exposing (attribute, class, id, type_, value)
import Html.Events exposing (onInput, onSubmit)
import Map.Object as Object exposing (Object)
import Turn exposing (Turn)


{-| `failed` is true after a search that found nothing, until the player writes something else.
-}
type alias State =
    { name : String
    , failed : Bool
    }


init : State
init =
    { name = "", failed = False }


{-| In this order: the name of a planet, the number of a fleet of the player ("Fleet #58", "#58" or "58"), the name of a fleet,
and the beginning of the name of a planet.
-}
search : Turn -> String -> Maybe Object
search turn name =
    let
        wanted =
            String.trim name |> String.toLower

        planets isIt =
            turn.planets |> List.filter (.name >> String.toLower >> isIt) |> List.head |> Maybe.map Object.Planet

        number =
            (if String.startsWith "fleet" wanted then
                String.dropLeft 5 wanted

             else
                wanted
            )
                |> String.trim
                |> (\rest ->
                        if String.startsWith "#" rest then
                            String.dropLeft 1 rest

                        else
                            rest
                   )
                |> String.trim
                |> String.toInt

        numbered =
            number |> Maybe.andThen (\one -> Turn.fleetWith { owner = turn.player, number = one - 1 } turn) |> Maybe.map Object.Fleet

        named =
            turn.fleets
                |> List.filter (\fleet -> List.member wanted [ String.toLower fleet.name, String.toLower (Object.name turn (Object.Fleet fleet)) ])
                |> List.head
                |> Maybe.map Object.Fleet
    in
    if wanted == "" then
        Nothing

    else
        [ planets ((==) wanted), numbered, named, planets (String.startsWith wanted) ] |> List.filterMap identity |> List.head


view : { change : String -> msg, ok : msg, cancel : msg } -> State -> Html msg
view { change, ok, cancel } { name, failed } =
    Dialog.view { title = "Find Planet or Fleet", cancel = cancel }
        [ form [ class "flex flex-col gap-3", onSubmit ok ]
            [ label [ class "flex flex-wrap gap-2 items-center" ]
                [ text "Find:"
                , input [ id "find", type_ "text", class "input input-sm grow", attribute "autocomplete" "off", value name, onInput change ] []
                ]
            , if failed then
                p [ attribute "role" "alert", class "text-error" ] [ text "Sorry, can't find a planet or fleet by that name." ]

              else
                text ""
            , Dialog.buttons
                { ok =
                    if String.isEmpty (String.trim name) then
                        Nothing

                    else
                        Just ok
                , cancel = cancel
                }
            ]
        ]
