module WaypointTask exposing (Note, notes, view)

{-| The tile where the player chooses what a fleet does at a waypoint (DrawFleetOrder and ShipCommandProc in shipui.c of
the original).
-}

import Diamond
import Format
import Html exposing (Html, button, div, input, label, option, p, select, span, text)
import Html.Attributes exposing (attribute, class, classList, selected, type_, value)
import Html.Events exposing (on, onClick, targetValue)
import Json.Decode as Decode
import Orders
import Pane
import Turn exposing (CargoKind(..), Fleet, Target, TargetKind(..), Task(..), TransportAction(..), TransportOrder, Turn)
import ZipOrders exposing (ZipOrder)


{-| `target` is Nothing where the fleet is now.
-}
type alias Place =
    { position : Turn.Point
    , target : Maybe Target
    , task : Maybe Task
    }


{-| `zipOrders` are those of the player, that `customize` changes from the present ones.
-}
type alias Config msg =
    { set : Maybe Task -> msg
    , change : (Task -> Task) -> msg
    , zipOrders : List ZipOrder
    , customize : List TransportOrder -> msg
    , diamond : Diamond.Config msg
    }


{-| Without any Config, the player cannot change the task.
-}
view : Maybe (Config msg) -> Turn -> Fleet -> Place -> Html msg
view maybeConfig turn fleet place =
    div [ class "flex flex-col gap-1" ]
        (case maybeConfig of
            Just config ->
                div [ class "flex gap-1 items-center" ]
                    [ chooser config.set turn place
                    , case place.task of
                        Just (Transport list) ->
                            zipOrdersMenu config list

                        _ ->
                            text ""
                    ]
                    :: (place.task |> Maybe.map (parameters config turn fleet) |> Maybe.withDefault [])
                    ++ List.map viewNote (notes turn fleet place)

            Nothing ->
                text (place.task |> Maybe.map Orders.describe |> Maybe.withDefault none) :: List.map viewNote (notes turn fleet place)
        )


none : String
none =
    "(no task here)"


{-| To merge where it is, a fleet has the button Merge.
-}
chooser : (Maybe Task -> msg) -> Turn -> Place -> Html msg
chooser set turn { target, task } =
    let
        others =
            turn.players |> List.filter (\{ id, dead } -> id /= turn.player && not dead)

        choices =
            List.concat
                [ [ Nothing, Just (Transport []), Just Colonize, Just RemoteMine ]
                , if target == Nothing && task /= Just Merge then
                    []

                  else
                    [ Just Merge ]
                , [ Just Scrap, Just (LayMines Nothing), Just (Patrol { range = Just 50, warp = Nothing }), Just Route ]
                , others |> List.take 1 |> List.map (.id >> Transfer >> Just)
                ]
    in
    choose "Waypoint Task" (List.map (\choice -> ( name choice, choice )) choices) (name task) set


name : Maybe Task -> String
name task =
    case task of
        Nothing ->
            none

        Just (Transport _) ->
            "Transport"

        Just (LayMines _) ->
            "Lay Mine Field"

        Just (Patrol _) ->
            "Patrol"

        Just other ->
            Orders.describe other


{-| A list of names and what they mean. What is chosen again changes nothing.
-}
choose : String -> List ( String, a ) -> String -> (a -> msg) -> Html msg
choose what choices now toMsg =
    let
        picked =
            Decode.andThen
                (\chosen ->
                    case List.filter (Tuple.first >> (==) chosen) choices of
                        ( key, value_ ) :: _ ->
                            if key == now then
                                Decode.fail "the same"

                            else
                                Decode.succeed (toMsg value_)

                        [] ->
                            Decode.fail "not in the list"
                )
                targetValue
    in
    select [ class "select select-xs w-full pointer-coarse:select-md", attribute "aria-label" what, on "change" picked ]
        (List.map (\( key, _ ) -> option [ value key, selected (key == now) ] [ text key ]) choices)


parameters : Config msg -> Turn -> Fleet -> Task -> List (Html msg)
parameters config turn fleet task =
    let
        set =
            Just >> config.set
    in
    case task of
        Transport list ->
            transport config fleet list

        LayMines years ->
            let
                duration time =
                    case time of
                        Nothing ->
                            "indefinitely"

                        Just 1 ->
                            "for 1 year"

                        Just count ->
                            "for " ++ String.fromInt count ++ " years"
            in
            [ choose "Lay Mine Field" (List.map (\time -> ( duration time, time )) (List.map Just (List.range 1 5) ++ [ Nothing ])) (duration years) (LayMines >> set) ]

        Patrol patrol ->
            let
                within range =
                    range |> Maybe.map (\distance -> "within " ++ String.fromInt distance ++ " l.y.") |> Maybe.withDefault "any enemy"

                changePatrol new =
                    config.change
                        (\present ->
                            case present of
                                Patrol now ->
                                    Patrol (new now)

                                _ ->
                                    present
                        )

                warp speed =
                    speed |> Maybe.map (\factor -> "Warp " ++ String.fromInt factor) |> Maybe.withDefault "Automatic"
            in
            [ row "Intercept"
                (choose "Intercept" (List.map (\range -> ( within range, range )) (List.map ((*) 50 >> Just) (List.range 1 11) ++ [ Nothing ])) (within patrol.range) (\range -> changePatrol (\now -> { now | range = range })))
            , row "Warp Factor"
                (choose "Warp Factor of the patrol" (List.map (\speed -> ( warp speed, speed )) (Nothing :: List.map Just (List.range 1 10))) (warp patrol.warp) (\speed -> changePatrol (\now -> { now | warp = speed })))
            ]

        Transfer to ->
            let
                others =
                    turn.players |> List.filter (\{ id, dead } -> id == to || (id /= turn.player && not dead)) |> List.map (\{ id } -> ( Turn.playerName turn id, id ))
            in
            [ choose "Transfer Fleet" others (Turn.playerName turn to) (Transfer >> set) ]

        _ ->
            []


row : String -> Html msg -> Html msg
row title content =
    div [ class "grid grid-cols-2 items-center" ] [ span [ class "opacity-70" ] [ text title ], content ]


{-| Orders for all the cargoes at once.
-}
zipOrdersMenu : Config msg -> List TransportOrder -> Html msg
zipOrdersMenu config list =
    let
        zip title orders =
            { name = title, isNow = Nothing, msg = config.set (Just (Transport orders)) }
    in
    Diamond.view config.diamond
        "Zip Orders"
        [ [ zip "QuikLoad" Orders.quikLoad, zip "QuikDrop" Orders.quikDrop, zip "WaitLoad" Orders.waitLoad, zip "Clear" [] ]
        , List.map (\custom -> zip custom.name custom.orders) config.zipOrders
        , [ { name = "<Customize>", isNow = Nothing, msg = config.customize list } ]
        ]


{-| Without a hold, a fleet only carries fuel.
-}
transport : Config msg -> Fleet -> List TransportOrder -> List (Html msg)
transport config fleet list =
    let
        cargoes =
            if (fleet.orders |> Maybe.map .cargoCapacity |> Maybe.withDefault 0) == 0 then
                [ Fuel ]

            else
                [ Fuel, Ironium, Boranium, Germanium, Colonists ]

        change cargo new =
            config.change
                (\present ->
                    case present of
                        Transport now ->
                            [ Ironium, Boranium, Germanium, Colonists, Fuel ]
                                |> List.filterMap
                                    (\one ->
                                        if one == cargo then
                                            new (orderFor one now)

                                        else
                                            orderFor one now
                                    )
                                |> Transport

                        _ ->
                            present
                )
    in
    List.map (\cargo -> cargoRow cargo (orderFor cargo list) (change cargo)) cargoes


orderFor : CargoKind -> List TransportOrder -> Maybe TransportOrder
orderFor cargo =
    List.filter (.cargo >> (==) cargo) >> List.head


cargoRow : CargoKind -> Maybe TransportOrder -> ((Maybe TransportOrder -> Maybe TransportOrder) -> msg) -> Html msg
cargoRow cargo order set =
    let
        title =
            Orders.cargoName cargo

        actions =
            ( "(no action)", Nothing )
                :: List.map (\action -> ( Orders.actionName cargo action, Just action ))
                    [ LoadAll, UnloadAll, LoadExactly, UnloadExactly, FillTo, WaitFor, LoadDunnage, SetAmountTo, SetWaypointTo ]

        with now action =
            { cargo = cargo
            , action = action
            , amount =
                if hasAmount action then
                    now |> Maybe.map .amount |> Maybe.withDefault 0 |> clamp 0 (most action)

                else
                    0
            }
    in
    div [ class "flex gap-1 items-center" ]
        [ span [ class "w-24 shrink-0", class (Pane.mineralText cargo) ] [ text title ]
        , div [ class "grow min-w-0" ] [ choose title actions (order |> Maybe.map (.action >> Orders.actionName cargo) |> Maybe.withDefault "(no action)") (\action -> set (\now -> Maybe.map (with now) action)) ]
        , case order of
            Just present ->
                if hasAmount present.action then
                    label [ class "flex items-center gap-1" ]
                        [ input
                            [ class "input input-xs w-14 px-1 text-right"
                            , attribute "inputmode" "numeric"
                            , attribute "aria-label" ("Amount of " ++ title)
                            , value (String.fromInt present.amount)
                            , on "change" (targetValue |> Decode.map (\typed -> set (Maybe.map (\now -> { now | amount = String.toInt (String.trim typed) |> Maybe.withDefault now.amount |> clamp 0 (most now.action) }))))
                            ]
                            []
                        , text (unit present)
                        ]

                else
                    text ""

            Nothing ->
                text ""
        ]


hasAmount : TransportAction -> Bool
hasAmount action =
    not (List.member action [ LoadAll, UnloadAll, LoadDunnage ])


isPercent : TransportAction -> Bool
isPercent action =
    List.member action [ FillTo, WaitFor ]


{-| The most that the files of the original can have for an amount.
-}
most : TransportAction -> Int
most action =
    if isPercent action then
        100

    else
        4000


unit : TransportOrder -> String
unit { cargo, action } =
    if isPercent action then
        "%"

    else if cargo == Fuel then
        "mg"

    else
        "kT"



-- NOTES


{-| What the original says about a task. It is a problem when the task will fail. `minerals` are amounts to show under it.
-}
type alias Note =
    { text : String, problem : Bool, minerals : List ( CargoKind, Int ) }


notes : Turn -> Fleet -> Place -> List Note
notes turn fleet { position, target, task } =
    let
        problem message =
            [ { text = message, problem = True, minerals = [] } ]

        note message =
            [ { text = message, problem = False, minerals = [] } ]

        any has =
            fleet.composition |> List.any (\{ design } -> List.any (\one -> one.id == design && has one) turn.designs)
    in
    case task of
        Just Scrap ->
            note "Note: All ships in the fleet will be dismantled. Some of the minerals can be recovered."

        Just Merge ->
            -- Where the fleet is, nobody chooses it: the fleet arrived with this task
            if List.member (Maybe.map .kind target) [ Nothing, Just ToFleet ] then
                []

            else
                problem "Warning: The destination waypoint is not a fleet. The merge will not be sucessful."

        Just (LayMines _) ->
            case fleet.orders |> Maybe.map .mines |> Maybe.withDefault 0 of
                0 ->
                    problem "Warning: This fleet has no mine laying pods."

                mines ->
                    note ("This fleet can lay " ++ String.fromInt mines ++ " mines per year.")

        Just Colonize ->
            if not (any .colonizes) then
                problem "Warning: The colonize mission cannot be carried out because none of your ships in this fleet have a colonization module in them."

            else if (fleet.cargo |> Maybe.map .colonists |> Maybe.withDefault 0) == 0 then
                problem "Remember to load colonists before embarking on the mission!"

            else
                note "Note: All ships in the fleet will be dismantled to provide supplies for the colonists."

        Just RemoteMine ->
            if not (any (.robots >> (<) 0)) then
                problem "Warning: This fleet contains no ships with remote mining modules on them. This mission will be unsuccessful."

            else
                mining turn fleet position problem note

        _ ->
            []


mining : Turn -> Fleet -> Turn.Point -> (String -> List Note) -> (String -> List Note) -> List Note
mining turn fleet position problem note =
    let
        orbital planet =
            planet.economy |> Maybe.map .orbital |> Maybe.withDefault False

        robotsOf design =
            turn.designs |> List.filter (\one -> one.id == design) |> List.head |> Maybe.map .robots |> Maybe.withDefault 0

        -- A fleet cannot do more
        robots =
            fleet.composition |> List.map (\{ design, ships } -> ships * robotsOf design) |> List.sum |> min 4000
    in
    case Turn.planetAt position turn of
        Just planet ->
            if planet.owner /= Nothing && not (orbital planet) then
                problem "Note: You can only mine uninhabited planets."

            else
                case planet.concentration of
                    Just { ironium, boranium, germanium } ->
                        [ { text = "Mining Rate per Year:"
                          , problem = False
                          , minerals = [ ( Ironium, ironium ), ( Boranium, boranium ), ( Germanium, germanium ) ] |> List.map (Tuple.mapSecond (\concentration -> robots * concentration // 100))
                          }
                        ]

                    Nothing ->
                        note "Planetary data not available to estimate mineral mining rates."

        Nothing ->
            problem "Note: You can only mine uninhabited planets."


viewNote : Note -> Html msg
viewNote note =
    div
        [ class "text-sm"
        , class
            (if note.problem then
                "text-red-400"

             else
                ""
            )
        ]
        [ p [ classList [ ( "opacity-70", not note.problem ) ] ] [ text note.text ]
        , if List.isEmpty note.minerals then
            text ""

          else
            p [ class "flex flex-wrap gap-x-3" ] (List.map viewMineral note.minerals)
        ]


{-| Only the number has the color of the mineral.
-}
viewMineral : ( CargoKind, Int ) -> Html msg
viewMineral ( kind, amount ) =
    span [ Html.Attributes.title (Orders.cargoName kind) ]
        [ span [ class (Pane.mineralText kind) ] [ text (Format.number amount) ], text "kT" ]
