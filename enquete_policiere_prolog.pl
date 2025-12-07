% ============================================================
%  Projet IA – Enquête policière en PROLOG (Phase 2 : Modélisation)
%  + Interface Web (SWI‑Prolog HTTP)
%  Fichier unique : faits + règles + cas spéciaux + utilitaires + serveur HTTP
%  SWI-Prolog recommandé (swipl)
% ============================================================

:- module(enquete_policiere, [
    % Requêtes principales (moteur logique)
    is_guilty/2,
    innocent/2,
    explain_guilt/3,
    find_all_guilty/2,
    % Serveur HTTP
    server/1,
    stop_server/1
]).

/* -----------------------------------------------------------
   LIBRAIRIES HTTP (SWI-Prolog)
----------------------------------------------------------- */
:- use_module(library(http/thread_httpd)).
:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_parameters)).
:- use_module(library(http/html_write)).
:- use_module(library(http/http_json)).

:- multifile http:location/3.
http:location(api, '/api', []).  % /api/... pour endpoints JSON

/* -----------------------------------------------------------
   DÉCLARATIONS DYNAMIQUES (facultatif : permet d’ajouter/supprimer à chaud)
----------------------------------------------------------- */

:- discontiguous has_motive/2.
:- discontiguous was_near_crime_scene/2.
:- discontiguous has_fingerprint_on_weapon/2.
:- discontiguous temoin/2.
:- discontiguous eyewitness_identification/2.
:- discontiguous fiable/1.
:- discontiguous non_fiable/1.
:- discontiguous utilise_avant_crime/2.
:- discontiguous arme_du_crime/2.
:- discontiguous alibi/3.
:- discontiguous crime/3.

:- dynamic suspect/1.
:- dynamic crime_type/1.
:- dynamic has_motive/2.
:- dynamic was_near_crime_scene/2.
:- dynamic has_fingerprint_on_weapon/2.
:- dynamic has_bank_transaction/2.
:- dynamic owns_fake_identity/2.
:- dynamic temoin/2.
:- dynamic eyewitness_identification/2.
:- dynamic fiable/1.
:- dynamic non_fiable/1.
:- dynamic utilise_avant_crime/2.
:- dynamic arme_du_crime/2.
:- dynamic alibi/3.
:- dynamic crime/3.

/* -----------------------------------------------------------
   FAITS (dataset fourni)
----------------------------------------------------------- */

% Types de crimes
crime_type(assassinat).
crime_type(vol).
crime_type(escroquerie).

% Suspects
suspect(john).
suspect(mary).
suspect(alice).
suspect(bruno).
suspect(sophie).

% Indices (faits)
% VOL – John
has_motive(john, vol).
was_near_crime_scene(john, vol).
has_fingerprint_on_weapon(john, vol).

% ASSASSINAT – Mary
has_motive(mary, assassinat).
was_near_crime_scene(mary, assassinat).
has_fingerprint_on_weapon(mary, assassinat).

% ESCROQUERIE – Alice / Bruno / Sophie
has_motive(alice, escroquerie).
has_bank_transaction(alice, escroquerie).

has_bank_transaction(bruno, escroquerie).
owns_fake_identity(sophie, escroquerie).

% Cas spéciaux – Témoins
temoin(paul, assassinat).
eyewitness_identification(mary, assassinat).   % Paul dit avoir vu Mary
fiable(paul).

temoin(julie, vol).
eyewitness_identification(john, vol).
non_fiable(julie).

% Faux positifs (empreintes présentes avant le crime)
utilise_avant_crime(john, couteau).
arme_du_crime(couteau, assassinat).

% Alibi & contexte du crime (exemple pour illustrer la règle d’innocence)
alibi(alice, restaurant, '20:00').
crime(escroquerie, '20:00', bureau).

/* -----------------------------------------------------------
   AIDES LOGIQUES (qualité du témoin, faux positifs)
----------------------------------------------------------- */

% Un témoin "valide" est un témoin déclaré fiable pour un type de crime
temoin_valide(T, Type) :-
    temoin(T, Type),
    fiable(T).

% Faux positif : empreinte sur l’arme mais laissée avant le crime
faux_positif(Suspect, CrimeType) :-
    has_fingerprint_on_weapon(Suspect, CrimeType),
    utilise_avant_crime(Suspect, Arme),
    arme_du_crime(Arme, CrimeType).

/* -----------------------------------------------------------
   INNOCENCE (alibi simple basé sur lieu/heure du crime)
----------------------------------------------------------- */

% Règle d’innocence : si, à l’heure du crime (Type, Heure, Lieu),
% le suspect a un alibi dans un autre lieu, il est innocent.
innocent(Suspect, CrimeType) :-
    crime(CrimeType, Heure, LieuCrime),
    alibi(Suspect, LieuAlibi, Heure),
    LieuAlibi \= LieuCrime.

/* -----------------------------------------------------------
   CULPABILITÉ (règles par type de crime)
----------------------------------------------------------- */

% VOL : mobile + présence + (empreinte OU témoin fiable) + pas d’innocence + pas de faux positif
is_guilty(Suspect, vol) :-
    has_motive(Suspect, vol),
    was_near_crime_scene(Suspect, vol),
    ( has_fingerprint_on_weapon(Suspect, vol)
    ; ( eyewitness_identification(Suspect, vol),
        temoin_valide(_, vol)  % au moins un témoin fiable pour ce type
      )
    ),
    \+ innocent(Suspect, vol),
    \+ faux_positif(Suspect, vol).

% ASSASSINAT : mobile + présence + (empreinte OU témoin fiable) + pas d’innocence + pas de faux positif
is_guilty(Suspect, assassinat) :-
    has_motive(Suspect, assassinat),
    was_near_crime_scene(Suspect, assassinat),
    ( has_fingerprint_on_weapon(Suspect, assassinat)
    ; ( eyewitness_identification(Suspect, assassinat),
        temoin_valide(_, assassinat)
      )
    ),
    \+ innocent(Suspect, assassinat),
    \+ faux_positif(Suspect, assassinat).

% ESCROQUERIE : mobile (optionnel) + (transaction OU fausse identité) + pas d’innocence
% NB : on peut exiger le mobile selon le niveau de sévérité voulu.
is_guilty(Suspect, escroquerie) :-
    ( has_bank_transaction(Suspect, escroquerie)
    ; owns_fake_identity(Suspect, escroquerie)
    ),
    \+ innocent(Suspect, escroquerie).

/* -----------------------------------------------------------
   EXPLICATIONS (justifications des décisions)
----------------------------------------------------------- */

% explain_guilt(S, Type, Evidence) : liste les éléments à charge retenus
explain_guilt(S, Type, Evidence) :-
    findall(E, evidence_true(S, Type, E), EvList),
    sort(EvList, Evidence).

% Énumération des étiquettes d’indices "vrais"
evidence_true(S, T, motive)           :- has_motive(S, T).
evidence_true(S, T, near_scene)       :- was_near_crime_scene(S, T).
evidence_true(S, T, fingerprint_wpn)  :- has_fingerprint_on_weapon(S, T).
evidence_true(S, T, bank_txn)         :- has_bank_transaction(S, T).
evidence_true(S, T, fake_identity)    :- owns_fake_identity(S, T).
evidence_true(S, T, eyewitness)       :- eyewitness_identification(S, T), temoin_valide(_, T).
evidence_true(S, T, no_innocence)     :- \+ innocent(S, T).
evidence_true(S, T, no_false_positive):- \+ faux_positif(S, T).

/* -----------------------------------------------------------
   OUTIL : liste des coupables par type
----------------------------------------------------------- */

% find_all_guilty(Type, Suspects) : renvoie tous les suspects jugés coupables
find_all_guilty(Type, Suspects) :-
    crime_type(Type),
    findall(S, (suspect(S), is_guilty(S, Type)), L),
    sort(L, Suspects).

/* -----------------------------------------------------------
   PROGRAMME PRINCIPAL – INTERFACE CONSOLE (inchangé)
----------------------------------------------------------- */

% main/0 : menu interactif
main :-
    writeln("=== Systeme Expert : Enquete Policiere ==="),
    writeln("1. Vérifier si un suspect est coupable d'un crime"),
    writeln("2. Lister tous les suspects coupables d'un type de crime"),
    writeln("3. Quitter"),
    writeln("Entrez votre choix (1/2/3) : "),
    read(Choice),
    handle_choice(Choice).

% Gestion des choix
handle_choice(1) :-
    writeln("Entrez le suspect (ex: john.) : "),
    read(Suspect),
    writeln("Entrez le type de crime (ex: vol.) : "),
    read(Type),
    ( is_guilty(Suspect, Type) ->
        format("✅ ~w est coupable de ~w.~n", [Suspect, Type])
    ;   format("❌ ~w n'est pas coupable de ~w.~n", [Suspect, Type])
    ),
    nl, main.

handle_choice(2) :-
    writeln("Entrez le type de crime (ex: vol.) : "),
    read(Type),
    writeln("=== Liste des coupables ==="),
    find_all_guilty(Type, Suspects),
    ( Suspects = [] -> writeln("Aucun suspect trouvé.")
    ;   print_suspects(Suspects)
    ),
    nl, main.

handle_choice(3) :-
    writeln("Au revoir !"), !.

handle_choice(_) :-
    writeln("Choix invalide, réessayez."), nl,
    main.

% Affichage des suspects
print_suspects([]).
print_suspects([H|T]) :-
    writeln(H),
    print_suspects(T).

/* ------------------- PRÉDICATS UTILITAIRES POUR LE SERVEUR HTTP ------------------- */

guilty_links([], []).
guilty_links([Type|Rest], [a([href=Href], Type)|Links]) :-
    format(atom(Href), '/guilty?type=~w', [Type]),
    guilty_links(Rest, Links).

/* -----------------------------------------------------------
   SERVEUR HTTP – HANDLERS & PAGES HTML
----------------------------------------------------------- */

% Handlers déclarés
:- http_handler(root(.),          home_handler,     []).
:- http_handler(root(suspects),   suspects_handler, []).
:- http_handler(root(suspect),    suspect_handler,  []).
:- http_handler(root(guilty),     guilty_handler,   []).
:- http_handler(root(check),      check_handler,    []).
:- http_handler(api(guilty),      api_guilty_handler, []).  % /api/guilty?type=...

% Démarrer / arrêter le serveur
server(Port) :-
    http_server(http_dispatch, [port(Port)]),
    format('➡️  Serveur HTTP démarré sur http://localhost:~w/\n', [Port]).

stop_server(Port) :-
    http_stop_server(Port, []),
    format('⏹️  Serveur HTTP arrêté (port ~w).\n', [Port]).

/* ---------------------- PAGES ---------------------- */

home_handler(_Request) :-
    findall(Type, crime_type(Type), Types),
    guilty_links(Types, Links),
    reply_html_page(
        title('Enquete Policiere'),
        [ \style_block,
          h1('Bienvenue sur le Systeme d\'Enquete'),
          \html(Links)
        ]).

suspects_handler(_Request) :-
    findall(S, suspect(S), Suspects),
    reply_html_page(
        title('Suspects'),
        [ \style_block,
          h1('Suspects'),
          \nav,
          hr([]),
          \suspects_list(Suspects),
          \footer
        ]).

suspect_handler(Request) :-
    http_parameters(Request, [ suspect(Suspect, [atom]) ]),
    findall(T, crime_type(T), Types),
    reply_html_page(
        title(['Dossier de ', Suspect]),
        [ \style_block,
          h1(['Dossier de ', Suspect]),
          \nav,
          hr([]),
          \cards_suspect_types(Suspect, Types),
          \footer
        ]).

guilty_handler(Request) :-
    http_parameters(Request, [ type(Type, [atom]) ]),
    ( crime_type(Type) ->
        find_all_guilty(Type, L),
        Title = ['Coupables pour ', Type],
        reply_html_page(
            title(Title),
            [ \style_block,
              h1(Title),
              \nav,
              hr([]),
              \guilty_list(Type, L),
              \footer
            ])
    ;   reply_html_page(title('Type invalide'), [ \style_block, p('Type de crime inconnu.') ])
    ).

check_handler(Request) :-
    http_parameters(Request, [
        suspect(Suspect, [atom]),
        type(Type, [atom])
    ]),
    ( crime_type(Type), suspect(Suspect) -> true ; fail ),
    ( is_guilty(Suspect, Type) -> Verdict = true ; Verdict = false ),
    ( Verdict == true -> Msg = ['✅ ', Suspect, ' est coupable de ', Type, '.']
    ;                     Msg = ['❌ ', Suspect, " n'est pas coupable de ", Type, '.']
    ),
    ( explain_guilt(Suspect, Type, Evidence) -> true ; Evidence = [] ),
    reply_html_page(
        title('Résultat'),
        [ \style_block,
          h1('Résultat'),
          \nav,
          hr([]),
          p(class=verdict, Msg),
          h3('Éléments pris en compte :'),
          \evidence_block(Evidence),
          p(a([href=HRef], 'Voir la fiche du suspect')), { format(atom(HRef), '/suspect?suspect=~w', [Suspect]) },
          \footer
        ]).

api_guilty_handler(Request) :-
    http_parameters(Request, [ type(Type, [atom]) ]),
    ( crime_type(Type) -> true ; throw(http_reply(bad_request('type invalide'))) ),
    find_all_guilty(Type, L),
    reply_json_dict(_{ type:Type, guilty:L }).

/* ------------------- COMPOSANTS HTML ------------------- */

style_block -->
    html(style([type='text/css'], '
body { font-family: Arial, sans-serif; background:#0b1020; color:#e6e9f3; }
h1 { font-size:28px; margin:16px 0; }
.card { background:#121832; border:1px solid #1e2949; border-radius:12px; padding:12px; margin:8px 0; }
.pill { display:inline-block; padding:2px 8px; border-radius:12px; background:#1a2342; }
    ')).

nav_bar -->
    html(nav([
        a([href='/'], 'Accueil'), ' | ',
        a([href='/suspects'], 'Suspects'), ' | ',
        a([href='/guilty?type=vol'], 'Coupables: vol'), ' | ',
        a([href='/guilty?type=assassinat'], 'Coupables: assassinat'), ' | ',
        a([href='/guilty?type=escroquerie'], 'Coupables: escroquerie')
    ])).

nav --> nav_bar.

footer --> html(footer([hr([]), p('© Enquête policière – SWI‑Prolog')])).

options_suspects -->
    { findall(S, suspect(S), L) },
    options_list(L).

options_crimes -->
    { findall(T, crime_type(T), L) },
    options_list(L).

options_list([]) --> [].
options_list([H|T]) --> html(option([value=H], H)), options_list(T).

suspects_list([]) --> html(p('Aucun suspect.')).
suspects_list([H|T]) -->
    html(div(class=card,[
        strong(H), ' – ', a([class=button, href=HRef], 'Ouvrir le dossier')
    ])),
    { format(atom(HRef), '/suspect?suspect=~w', [H]) },
    suspects_list(T).

cards_suspect_types(_Suspect, []) --> [].
cards_suspect_types(Suspect, [Type|Ts]) -->
    { ( is_guilty(Suspect, Type) -> Verdict = vrai ; Verdict = faux ),
      ( explain_guilt(Suspect, Type, E) -> Evid=E ; Evid=[] )
    },
    html(div(class='card', [
        h3(['Crime : ', Type]),
        p(['Verdict : ', \verdict_badge(Verdict)]),
        h4('Éléments :'),
        \evidence_block(Evid),
        a([class=button, href=Href], 'Tester à part'), { format(atom(Href), '/check?suspect=~w&type=~w', [Suspect,Type]) }
    ])),
    cards_suspect_types(Suspect, Ts).

verdict_badge(vrai) --> html(span(class=pill, '✅ Coupable')).
verdict_badge(faux) --> html(span(class=pill, '❌ Non coupable')).

% Liste des coupables pour un type
guilty_list(Type, []) --> html(p(['Aucun coupable trouvé pour ', Type, '.'])).
guilty_list(_Type, [H|T]) -->
    html(ul([ li([H, ' — ', a([href=Href], 'Voir')]) | Rest])),
    { format(atom(Href), '/suspect?suspect=~w', [H]), build_rest_links(T, Rest) }.

build_rest_links([], []).
build_rest_links([H|T], [li([H, ' — ', a([href=Href], 'Voir')])|Rest]) :-
    format(atom(Href), '/suspect?suspect=~w', [H]),
    build_rest_links(T, Rest).

% Bloc d'évidences sous forme de liste à puces
evidence_block([]) --> html(p(em('Aucun indice retenu.'))).
evidence_block(L)  --> html(ul(\evidence_items(L))).

evidence_items([]) --> [].
evidence_items([E|Es]) --> evidence_item(E), evidence_items(Es).

evidence_item(E) --> { (ev_label(E,L)->true; L=E) }, html(li(L)).

% Libellés lisibles

ev_label(motive,            'Mobile').
ev_label(near_scene,        'Présence près de la scène').
ev_label(fingerprint_wpn,   'Empreinte sur l\'arme').
ev_label(bank_txn,          'Transaction bancaire liée').
ev_label(fake_identity,     'Fausse identité').
ev_label(eyewitness,        'Témoin oculaire fiable').
ev_label(no_innocence,      'Aucun alibi exonérant').
ev_label(no_false_positive, 'Pas de faux positif détecté').

/* ===========================================================
   FIN DU FICHIER
   Utilisation :
   ?- [enquete_policiere_prolog].
   ?- server(8080).
   Naviguer sur http://localhost:8080/
=========================================================== */
