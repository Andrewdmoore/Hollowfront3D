# Chess at the Gambit Lounge

The six `Chess_Table_n` tables in Outpost-42's Gambit Lounge (Leisure Deck) are playable. Press **F** at a table and
you take the nearer free chair (`Sit_Chess_n_0` / `_1`). The board view (`ChessWindow`) opens, and you stay seated
while it's open. Closing it (Esc, F or its close button) stands you up.

## Playing

- **Against the computer:** Easy, Medium or Hard; play White, Black or a random colour; no clock, 5 min or 10 min.
- **Hot-seat:** two players at one screen, taking turns.
- **Challenge a player:** a 1 v 1 invite. The other player accepts or declines, and the inviter can cancel. This
  needs multiplayer (see below). Offline, the list says there's nobody to challenge.
- **The board:**
  - click a piece, then a square: dots show the legal squares, rings show the captures;
  - the last move and a king in check are highlighted;
  - promotion asks which piece you want.
- **Side panel:** the players and their clocks, the pieces each side has taken, the move list (SAN), and these
  buttons: Offer draw, Resign, Flip, New game.
- **Draw offers:** the computer accepts a draw only when it's behind.
- **Flags:** beating the computer sets `o42_chess_won_<level>`.

## The rules (`scripts/chess/chess_board.gd`)

`ChessBoard` holds the full rules:

- **Castling:** not out of, through or into check. The right is lost when the king or that rook moves, or when the
  rook is taken.
- **En passant:** only on the move straight after the double step, and never when it would expose the king.
- **Promotion:** to a queen, rook, bishop or knight.
- **The game ends** on:
  - check and checkmate;
  - stalemate;
  - the 50-move rule: 100 plies without a pawn move or a capture draw at once, unless the last move mates;
  - threefold repetition: the same pieces, side to move, castling and en passant rights, drawn at once;
  - a dead position: K v K, K + one minor v K, or bishops all on one colour.
- **Clocks:** a flag fall loses, unless the other side has no mating material (then it's a draw).
- **Hashing:** positions have a Zobrist key, used for repetition and the AI's table.

## The computer (`chess_ai.gd`)

- **Search:** negamax minimax with alpha-beta pruning, iterative deepening, quiescence (captures searched until the
  position is quiet), a transposition table and captures-first move ordering.
- **Evaluation:** material plus piece-square tables, with a separate endgame king table.
- **Easy:** searches 1 ply and blunders about a third of its moves on purpose (a random move, or the worst of a few).
  It picks the rest with wide noise.
- **Medium:** about 3 plies in roughly 1 s.
- **Hard:** up to 5 plies in roughly 2.5 s.
- **It never moves for itself:** it searches its own copy on a worker thread, and its move goes through
  `ChessMatch.submit_move`.

## Built for multiplayer

- **`ChessMatch`** owns the game. The board changes only through `submit_move(player, uci)`, which checks the player,
  the turn and that the move is legal. Resign, the draw offer and its answer, and the clock tick are its other
  entries. This is the server-authority path: clients ask, the authority's match decides, and `move_made` /
  `game_over` report the result.
- **`ChessLobby`** handles invites (`invite` / `accept` / `decline` / `cancel`) and the matches they start.
- **`ChessTransport`** is the interface the window talks to. The local transport (hot-seat and the computer) calls
  the lobby and the match directly.
- **`ChessNet`** is the online protocol, stubbed. It is a Node of `@rpc` functions:
  - **client → server:** `rpc_invite`, `rpc_answer_invite`, `rpc_cancel_invite`, `rpc_move`, `rpc_resign`,
    `rpc_offer_draw`, `rpc_answer_draw`;
  - **server → clients:** `on_invite`, `on_invite_closed`, `on_match`, `on_move`, `on_reject`, `on_draw_offer`,
    `on_over`.

  The server plays a move only as the RPC's sender id, then sends it to both players, who replay it on their own copy.
  `ChessNet.Transport` is the client side, a `ChessTransport` that sends the requests as RPCs. It goes into the game
  when there is a multiplayer session.

## Check

`godot --headless --path . -s res://tools/verify_chess.gd` checks:

- **Move generation:** perft on the five standard positions.
- **Edge cases:** castling, en passant, promotion, mate, stalemate, 50 moves, repetition, dead positions and SAN.
- **The match's refusals:** the wrong player, the wrong turn, illegal moves and moves after the end; plus draws,
  resignation and clocks.
- **The computer:** every level plays only legal moves, Medium and Hard find a mate in one, and Easy blunders on
  purpose; a whole game runs to its end.
- **Multiplayer:** the invite flow, and the RPC path in-process.
- **The window:** hot-seat by clicks, the promotion picker, and a game against Easy.
