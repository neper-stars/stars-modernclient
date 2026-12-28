module BattlePlans exposing (Change(..), Msg(..), State, Step(..), forFleet, init, update, view)

{-| The battle plans of the player (BattlePlansDlg in battleui.c of the original): what they change is ordered at once.
-}

import Designer
import Dialog
import Html exposing (Html, button, div, input, label, option, p, select, span, text)
import Html.Attributes exposing (attribute, checked, class, disabled, selected, type_, value)
import Html.Events exposing (on, onCheck, onClick, targetValue)
import Json.Decode as Decode
import Order exposing (Order(..))
import Rename
import Strategies
import Turn exposing (BattlePlan, Foes(..), Prey(..), Strategy, Tactic(..), Turn)


{-| `plan` is the ID of the one that the player looks at. `fleet` is the one that opened the dialog, and gets this plan at the
end, as in the original (LOWORD(wParam) == hwndBattleDD in shipui.c).
-}
type alias State =
    { plan : Int
    , fleet : Maybe Int
    , step : Step
    }


type Step
    = Looking
    | Naming String
    | Deleting


type Msg
    = Choose Int
    | Change Change
    | Copy
    | OpenName
    | ChangeName String
    | AcceptName
    | Delete
    | ConfirmDelete
    | Back
    | Close


{-| One field, and not all the strategy: the player can change another one before the screen shows this one.
-}
type Change
    = Primary Prey
    | Secondary Prey
    | Tactic Tactic
    | Attack Foes
    | DumpCargo Bool


init : Int -> State
init plan =
    { plan = plan, fleet = Nothing, step = Looking }


forFleet : { fleet : Int, plan : Int } -> State
forFleet { fleet, plan } =
    { plan = plan, fleet = Just fleet, step = Looking }


{-| The turn must have the last orders.
-}
update : Turn -> Msg -> State -> ( State, List Order )
update turn msg state =
    let
        plan =
            chosen turn state

        change id strategy =
            ChangeBattlePlan { id = id, strategy = strategy }
    in
    case msg of
        Choose id ->
            ( { state | plan = id, step = Looking }, [] )

        Change one ->
            ( { state | plan = plan.id, step = Looking }, [ change plan.id (with one plan.strategy) ] )

        -- The original also asks for the name of the copy
        Copy ->
            case freeId turn of
                Just id ->
                    let
                        strategy =
                            plan.strategy

                        name =
                            Designer.newName strategy.name
                    in
                    ( { state | plan = id, step = Naming name }, [ change id { strategy | name = name } ] )

                Nothing ->
                    ( state, [] )

        OpenName ->
            ( { state | plan = plan.id, step = Naming plan.strategy.name }, [] )

        ChangeName name ->
            ( { state | step = Naming name }, [] )

        AcceptName ->
            case state.step of
                Naming name ->
                    let
                        strategy =
                            plan.strategy
                    in
                    ( { state | plan = plan.id, step = Looking }
                    , if String.trim name == strategy.name then
                        []

                      else
                        [ change plan.id { strategy | name = String.trim name } ]
                    )

                _ ->
                    ( state, [] )

        Delete ->
            if List.any (.orders >> Maybe.map .battlePlan >> (==) (Just plan.id)) turn.fleets then
                ( { state | plan = plan.id, step = Deleting }, [] )

            else
                delete turn plan state

        ConfirmDelete ->
            delete turn plan state

        Back ->
            ( { state | step = Looking }, [] )

        Close ->
            let
                hasAnother number =
                    Turn.fleetWith { owner = turn.player, number = number } turn
                        |> Maybe.andThen .orders
                        |> Maybe.map (\{ battlePlan } -> battlePlan /= plan.id)
                        |> Maybe.withDefault False
            in
            ( state
            , case state.fleet of
                Just number ->
                    if hasAnother number then
                        [ UseBattlePlan { fleet = number, plan = plan.id } ]

                    else
                        []

                Nothing ->
                    []
            )


with : Change -> Strategy -> Strategy
with change strategy =
    case change of
        Primary prey ->
            { strategy | primary = prey }

        Secondary prey ->
            { strategy | secondary = prey }

        Tactic tactic ->
            { strategy | tactic = tactic }

        Attack foes ->
            { strategy | attack = foes }

        DumpCargo dump ->
            { strategy | dumpCargo = dump }


{-| The one before it takes its place, like for the fleets.
-}
delete : Turn -> BattlePlan -> State -> ( State, List Order )
delete turn plan state =
    let
        before =
            turn.battlePlans |> List.map .id |> List.foldl beforeIt ( 0, False ) |> Tuple.first

        beforeIt id ( last, found ) =
            if found || id == plan.id then
                ( last, True )

            else
                ( id, False )
    in
    ( { state | plan = before, step = Looking }, [ DeleteBattlePlan plan.id ] )


{-| The default one when the plan does not exist: it always does once the engine has done the orders.
-}
chosen : Turn -> State -> BattlePlan
chosen turn { plan } =
    let
        default =
            { id = 0
            , permanent = True
            , strategy = { name = "Default", primary = NoPrey, secondary = NoPrey, tactic = Disengage, attack = Nobody, dumpCargo = False }
            }
    in
    case List.filter (.id >> (==) plan) turn.battlePlans of
        found :: _ ->
            found

        [] ->
            turn.battlePlans |> List.head |> Maybe.withDefault default


{-| Nothing when the player cannot have more plans.
-}
freeId : Turn -> Maybe Int
freeId { battlePlans, battlePlanRules } =
    List.range 0 (battlePlanRules.most - 1) |> List.filter (\id -> not (List.any (.id >> (==) id) battlePlans)) |> List.head


{-| `change` is Nothing when the player cannot give orders.
-}
view : { change : Maybe (Msg -> msg), choose : Int -> msg, close : msg } -> Turn -> State -> Html msg
view config turn state =
    case ( config.change, state.step ) of
        ( Just change, Naming name ) ->
            Rename.view { title = "Rename Battle Plan", change = ChangeName >> change, ok = change AcceptName, cancel = change Back } name

        ( Just change, Deleting ) ->
            Dialog.view { title = "Battle Plans", cancel = change Back }
                [ p [] [ text "You currently have fleets using this battle plan. If you delete this plan they will be assigned the next plan up in the list." ]
                , Dialog.buttons { ok = Just (change ConfirmDelete), cancel = change Back }
                ]

        _ ->
            viewPlan config turn (chosen turn state)


viewPlan : { change : Maybe (Msg -> msg), choose : Int -> msg, close : msg } -> Turn -> BattlePlan -> Html msg
viewPlan { change, choose, close } turn { id, permanent, strategy } =
    let
        act msg possible =
            case ( change, possible ) of
                ( Just toMsg, True ) ->
                    onClick (toMsg msg)

                _ ->
                    disabled True

        set toChange =
            Maybe.map (\toMsg -> toChange >> Change >> toMsg) change

        -- Everyone is an enemy when there is nothing to choose
        ( attack, setAttack ) =
            if List.isEmpty turn.battlePlanRules.foes then
                ( Everyone, Nothing )

            else
                ( strategy.attack, set Attack )
    in
    Dialog.view { title = "Battle Plans", cancel = close }
        [ div [ class "flex flex-wrap gap-2 items-end" ]
            [ div [ class "grow" ] [ field "Plan:" (List.map (\plan -> ( plan.strategy.name, plan.id )) turn.battlePlans) id (Just choose) ]
            , button [ type_ "button", class "btn btn-sm", act OpenName (not permanent) ] [ text "Rename..." ]
            ]
        , div [ class "grid sm:grid-cols-2 gap-x-4 gap-y-2" ]
            [ field "Primary Target:" Strategies.preys strategy.primary (set Primary)
            , field "Secondary Target:" Strategies.preys strategy.secondary (set Secondary)
            , field "Tactic:" Strategies.tactics strategy.tactic (set Tactic)
            , field "Attack Who:" (Strategies.foes turn) attack setAttack
            ]
        , p [ class "text-sm opacity-70 min-h-10" ] [ text (help strategy.tactic) ]
        , label [ class "flex gap-2 items-center" ]
            [ input
                [ type_ "checkbox"
                , class "checkbox checkbox-sm"
                , checked strategy.dumpCargo
                , set DumpCargo |> Maybe.map onCheck |> Maybe.withDefault (disabled True)
                ]
                []
            , text "Dump Cargo"
            ]
        , div [ class "flex flex-wrap justify-end gap-2" ]
            [ button [ type_ "button", class "btn btn-sm", act Delete (not permanent) ] [ text "Delete" ]
            , button [ type_ "button", class "btn btn-sm", act Copy (freeId turn /= Nothing) ] [ text "Copy" ]
            , button [ type_ "button", class "btn btn-sm btn-primary", onClick close ] [ text "Close" ]
            ]
        ]


{-| A list where the player chooses. Its values are places: two plans can have the same name.
-}
field : String -> List ( String, a ) -> a -> Maybe (a -> msg) -> Html msg
field name choices now toMsg =
    let
        picked send =
            targetValue
                |> Decode.andThen
                    (\place ->
                        case String.toInt place |> Maybe.andThen (\index -> List.drop index choices |> List.head) of
                            Just ( _, item ) ->
                                Decode.succeed (send item)

                            Nothing ->
                                Decode.fail "not in the list"
                    )

        choice index ( words, item ) =
            option [ value (String.fromInt index), selected (item == now) ] [ text words ]
    in
    label [ class "flex flex-col gap-1" ]
        [ span [ class "opacity-70" ] [ text name ]
        , select
            [ class "select select-sm w-full pointer-coarse:select-md"
            , attribute "aria-label" (String.replace ":" "" name)
            , toMsg |> Maybe.map (picked >> on "change") |> Maybe.withDefault (disabled True)
            ]
            (List.indexedMap choice choices)
        ]


{-| From the help of the original, that says nothing of the ratio but its difference with the net damage.
-}
help : Tactic -> String
help tactic =
    case tactic of
        Disengage ->
            "Attempt to run away as soon as possible. Seven squares of movement on the battle board are required to leave the battle."

        DisengageIfChallenged ->
            "Behaves like Maximize damage until the token takes damage and then it behaves like Disengage."

        MinimizeDamageToSelf ->
            "Attempt to move to the location from which this token can do the most damage to its target while taking the least damage from your enemies."

        MaximizeNetDamage ->
            "Attempt to get in range of the target class with all of your ships weapons, then move in such a way as to always do some damage while maximizing damage_done/damage_taken."

        MaximizeDamageRatio ->
            "Maximize Damage Ratio will not necessarily close to what may be considered the best location for your ships weapons if it is carrying both short and long range weapons."

        MaximizeDamage ->
            "Attempts to get in range of at least one ship of the target class with all your ships weapons, then tries to maximize the damage done. This tactic does not care about damage taken."
