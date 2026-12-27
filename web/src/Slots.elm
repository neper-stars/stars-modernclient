module Slots exposing (Editor, Msg(..), edit, isNaming, update, view)

{-| The dialog where the player keeps a few sets of orders under a name: production templates and zip orders (ZipProdDlg in
produceui.c and ZipOrderDlg in ship2ui.c of the original).
-}

import Dialog
import Dict exposing (Dict)
import Html exposing (Html, button, div, h3, input, label, text)
import Html.Attributes exposing (checked, class, disabled, name, type_)
import Html.Events exposing (onClick)
import Rename


{-| What is in each slot. `naming` is the new name while the player types it, and tells if something is imported after that.
-}
type alias Editor entry =
    { entries : Dict Int entry
    , slot : Int
    , naming : Maybe { name : String, imports : Bool }
    }


type Msg
    = Choose Int
    | Import
    | Delete
    | Rename
    | ChangeName String
    | AcceptName
    | CancelName


slots : List Int
slots =
    List.range 0 3


edit : Dict Int entry -> Editor entry
edit entries =
    { entries = entries, slot = 0, naming = Nothing }


{-| Another window is then in the place of the dialog.
-}
isNaming : Editor entry -> Bool
isNaming editor =
    editor.naming /= Nothing


chosen : Editor entry -> Maybe entry
chosen { entries, slot } =
    Dict.get slot entries


{-| `import_` makes an entry with a name. What is in a `fixed` slot keeps its name and stays, but can be imported again.
-}
update : { fixed : List Int, import_ : String -> { entry | name : String } } -> Msg -> Editor { entry | name : String } -> Editor { entry | name : String }
update { fixed, import_ } msg editor =
    let
        present =
            chosen editor |> Maybe.map .name |> Maybe.withDefault ("Custom #" ++ String.fromInt editor.slot)

        set entry =
            { editor | naming = Nothing, entries = Dict.insert editor.slot entry editor.entries }

        isFixed =
            List.member editor.slot fixed
    in
    case msg of
        Choose slot ->
            { editor | slot = slot }

        Import ->
            if isFixed then
                set (import_ present)

            else
                { editor | naming = Just { name = present, imports = True } }

        Delete ->
            if isFixed then
                editor

            else
                { editor | entries = Dict.remove editor.slot editor.entries }

        Rename ->
            { editor | naming = Just { name = present, imports = False } }

        ChangeName new ->
            { editor | naming = Maybe.map (\naming -> { naming | name = new }) editor.naming }

        AcceptName ->
            case editor.naming of
                Just naming ->
                    if naming.imports then
                        set (import_ (String.trim naming.name))

                    else
                        chosen editor |> Maybe.map (\entry -> set { entry | name = String.trim naming.name }) |> Maybe.withDefault editor

                Nothing ->
                    editor

        CancelName ->
            { editor | naming = Nothing }


{-| `content` shows what is in the chosen slot.
-}
type alias Config entry msg =
    { title : String
    , renameTitle : String
    , fixed : List Int
    , content : Maybe entry -> List (Html msg)
    , change : Msg -> msg
    , ok : msg
    , cancel : msg
    }


view : Config { entry | name : String } msg -> Editor { entry | name : String } -> Html msg
view ({ change } as config) editor =
    case editor.naming of
        Just naming ->
            Rename.view { title = config.renameTitle, change = ChangeName >> change, ok = change AcceptName, cancel = change CancelName } naming.name

        Nothing ->
            viewSlots config editor


viewSlots : Config { entry | name : String } msg -> Editor { entry | name : String } -> Html msg
viewSlots { title, fixed, content, change, ok, cancel } editor =
    let
        slotName slot =
            Dict.get slot editor.entries |> Maybe.map .name |> Maybe.withDefault ("<Unused " ++ String.fromInt (slot + 1) ++ ">")

        viewSlot slot =
            label [ class "flex gap-2 items-center cursor-pointer" ]
                [ input [ type_ "radio", name "slot", class "radio radio-sm", checked (slot == editor.slot), onClick (change (Choose slot)) ] []
                , text (slotName slot)
                ]

        command label_ useless msg =
            button [ type_ "button", class "btn btn-sm", disabled useless, onClick (change msg) ] [ text label_ ]

        stays =
            List.member editor.slot fixed || chosen editor == Nothing
    in
    Dialog.view { title = title, cancel = cancel }
        [ div [ class "grid gap-4 sm:grid-cols-2" ]
            [ div [ class "flex flex-col gap-2" ]
                [ h3 [ class "font-bold opacity-70" ] [ text "Custom Orders" ]
                , div [ class "flex flex-col gap-1" ] (List.map viewSlot slots)
                , div [ class "flex gap-2" ] [ command "Import" False Import, command "Delete" stays Delete, command "Rename" stays Rename ]
                ]
            , div [ class "flex flex-col gap-2" ] (content (chosen editor))
            ]
        , Dialog.buttons { ok = Just ok, cancel = cancel }
        ]
