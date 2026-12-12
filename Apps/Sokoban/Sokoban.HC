
#define MAX_GW      10
#define MAX_GH      10
#define CELL        36
#define UNDO_MAX    256
#define MAX_INT      8

#define PLAY_X      40
#define PLAY_Y      20
#define SK_PANEL_W   112
#define SK_R_MARGIN    4
#define PANEL_X    (GR_WIDTH  - SK_PANEL_W - SK_R_MARGIN)
#define PANEL_Y     20
#define PLAY_W     (PANEL_X - PLAY_X - 20)
#define PLAY_H     (GR_HEIGHT - PLAY_Y - 10)

#define T_VOID   0
#define T_WALL   1
#define T_FLOOR  2
#define T_GOAL   3

#define O_NONE   0
#define O_BOX    1

U8 gfloor[MAX_GH * MAX_GW];
U8 gobjs[MAX_GH * MAX_GW];
I64 gw = 0, gh = 0;
I64 player_x = 0, player_y = 0;
I64 boxes_on_goal = 0;
I64 total_goals = 0;
I64 moves = 0, pushes = 0;
I64 cur_level = 0;
Bool level_done = FALSE;
Bool running = FALSE;

I64 undo_px[UNDO_MAX], undo_py[UNDO_MAX];
I64 undo_bx[UNDO_MAX], undo_by[UNDO_MAX];
I64 undo_top = 0;

U64 g_seed = 0;
U64 g_rng = 0;
U8 gvisit[MAX_GH * MAX_GW];
I64 stk_x[MAX_GH * MAX_GW];
I64 stk_y[MAX_GH * MAX_GW];
I64 g_dx[4]={-1, 1, 0, 0};
I64 g_dy[4]={ 0, 0,-1, 1};

I64 GF(I64 x, I64 y)
{
  return gfloor[y * gw + x];
}
I64 GO(I64 x, I64 y)
{
  return gobjs[y * gw + x];
}
U0 SetGF(I64 x, I64 y, U8 v)
{
  gfloor[y * gw + x] = v;
}
U0 SetGO(I64 x, I64 y, U8 v)
{
  gobjs[y * gw + x] = v;
}

I64 NextRnd(I64 n)
{
  g_rng = g_rng * 6364136223846793005 + 1442695040888963407;
  if (n <= 1) return 0;
  return (g_rng >> 33) % n;
}

Bool FreeCell(I64 x, I64 y)
{
  if (x < 0 || x >= gw || y < 0 || y >= gh) return FALSE;
  if (gfloor[y * gw + x] == T_WALL) return FALSE;
  if (gobjs[y * gw + x] == O_BOX) return FALSE;
  return TRUE;
}

Bool Reachable(I64 sx, I64 sy, I64 tx, I64 ty)
{
  I64 top, cx, cy, nx, ny, i;
  if (!FreeCell(sx, sy) || !FreeCell(tx, ty)) return FALSE;
  MemSet(gvisit, 0, sizeof(gvisit));
  stk_x[0] = sx;
  stk_y[0] = sy;
  gvisit[sy * gw + sx] = 1;
  top = 1;
  while (top > 0)
  {
    top--;
    cx = stk_x[top];
    cy = stk_y[top];
    if (cx == tx && cy == ty) return TRUE;
    for (i = 0; i < 4; i++)
    {
      nx = cx + g_dx[i];
      ny = cy + g_dy[i];
      if (FreeCell(nx, ny) && !gvisit[ny * gw + nx])
      {
        gvisit[ny * gw + nx] = 1;
        stk_x[top] = nx;
        stk_y[top] = ny;
        top++;
      }
    }
  }
  return FALSE;
}

U0 PlayerReloc()
{
  I64 top, cx, cy, nx, ny, i;
  if (gfloor[player_y * gw + player_x] != T_GOAL) return;
  MemSet(gvisit, 0, sizeof(gvisit));
  stk_x[0] = player_x;
  stk_y[0] = player_y;
  gvisit[player_y * gw + player_x] = 1;
  top = 1;
  while (top > 0)
  {
    top--;
    cx = stk_x[top];
    cy = stk_y[top];
    if (gfloor[cy * gw + cx] != T_GOAL)
    {
      player_x = cx;
      player_y = cy;
      return;
    }
    for (i = 0; i < 4; i++)
    {
      nx = cx + g_dx[i];
      ny = cy + g_dy[i];
      if (FreeCell(nx, ny) && !gvisit[ny * gw + nx])
      {
        gvisit[ny * gw + nx] = 1;
        stk_x[top] = nx;
        stk_y[top] = ny;
        top++;
      }
    }
  }
}

U0 GenLevel(I64 L, I64 salt)
{
  I64 iw, ih, nb, maxb;
  I64 r, c, x, y;
  I64 placed, tries;
  I64 npulls, done, att;
  I64 bx, by, dir, p1x, p1y, p2x, p2y;
  I64 k, dstart;
  Bool moved, progress;

  player_x = 0;
  player_y = 0;
  boxes_on_goal = 0;
  total_goals = 0;
  moves = 0;
  pushes = 0;
  undo_top = 0;
  level_done = FALSE;

  g_rng = g_seed + L * 0x9E3779B97F4A7C15 + salt * 0x2545F4914F6CDD1D;
  NextRnd(97);
  NextRnd(97);

  iw = 4 + L / 3;
  ih = 4 + L / 3;
  if (iw > MAX_INT) iw = MAX_INT;
  if (ih > MAX_INT) ih = MAX_INT;
  gw = iw + 2;
  gh = ih + 2;

  nb = 1 + L / 3;
  maxb = iw * ih / 5;
  if (maxb < 1) maxb = 1;
  if (nb > maxb) nb = maxb;

  for (r = 0; r < gh; r++)
    for (c = 0; c < gw; c++)
    {
      gobjs[r * gw + c] = O_NONE;
      if (r == 0 || r == gh - 1 || c == 0 || c == gw - 1)
        gfloor[r * gw + c] = T_WALL;
      else
        gfloor[r * gw + c] = T_FLOOR;
    }

  placed = 0;
  tries = 0;
  while (placed < nb && tries < 2000)
  {
    tries++;
    x = 1 + NextRnd(iw);
    y = 1 + NextRnd(ih);
    if (gfloor[y * gw + x] != T_GOAL &&
        gfloor[y * gw + (x - 1)] != T_GOAL && gfloor[y * gw + (x + 1)] != T_GOAL &&
        gfloor[(y - 1) * gw + x] != T_GOAL && gfloor[(y + 1) * gw + x] != T_GOAL)
    {
      gfloor[y * gw + x] = T_GOAL;
      gobjs[y * gw + x] = O_BOX;
      placed++;
    }
  }
  total_goals = placed;

  player_x = 1;
  player_y = 1;
  tries = 0;
  while (tries < 500)
  {
    tries++;
    x = 1 + NextRnd(iw);
    y = 1 + NextRnd(ih);
    if (gobjs[y * gw + x] != O_BOX && gfloor[y * gw + x] != T_GOAL)
    {
      player_x = x;
      player_y = y;
      tries = 10000;
    }
  }
  if (gobjs[player_y * gw + player_x] == O_BOX ||
      gfloor[player_y * gw + player_x] == T_GOAL)
    for (y = 1; y <= ih; y++)
      for (x = 1; x <= iw; x++)
        if (gobjs[y * gw + x] != O_BOX && gfloor[y * gw + x] != T_GOAL)
        {
          player_x = x;
          player_y = y;
        }

  npulls = (L + 3) * nb;
  if (npulls > 90) npulls = 90;
  done = 0;
  att = 0;
  while (done < npulls && att < npulls * 12 + 60)
  {
    att++;
    bx = -1;
    by = -1;
    tries = 0;
    while (tries < 40 && bx < 0)
    {
      tries++;
      x = 1 + NextRnd(iw);
      y = 1 + NextRnd(ih);
      if (gobjs[y * gw + x] == O_BOX)
      {
        bx = x;
        by = y;
      }
    }
    if (bx >= 0)
    {
      dir = NextRnd(4);
      p1x = bx - g_dx[dir];
      p1y = by - g_dy[dir];
      p2x = bx - 2 * g_dx[dir];
      p2y = by - 2 * g_dy[dir];
      if (FreeCell(p1x, p1y) && FreeCell(p2x, p2y) &&
          Reachable(player_x, player_y, p1x, p1y))
      {
        gobjs[by * gw + bx] = O_NONE;
        gobjs[p1y * gw + p1x] = O_BOX;
        player_x = p2x;
        player_y = p2y;
        done++;
      }
    }
  }

  boxes_on_goal = 0;
  for (y = 1; y <= ih; y++)
    for (x = 1; x <= iw; x++)
      if (gobjs[y * gw + x] == O_BOX && gfloor[y * gw + x] == T_GOAL)
        boxes_on_goal++;

  progress = TRUE;
  while (boxes_on_goal > 0 && progress)
  {
    progress = FALSE;
    for (y = 1; y <= ih; y++)
      for (x = 1; x <= iw; x++)
        if (gobjs[y * gw + x] == O_BOX && gfloor[y * gw + x] == T_GOAL)
        {
          bx = x;
          by = y;
          moved = FALSE;
          dstart = NextRnd(4);
          for (k = 0; k < 4 && !moved; k++)
          {
            dir = (dstart + k) % 4;
            p1x = bx - g_dx[dir];
            p1y = by - g_dy[dir];
            p2x = bx - 2 * g_dx[dir];
            p2y = by - 2 * g_dy[dir];
            if (FreeCell(p1x, p1y) && FreeCell(p2x, p2y) &&
                gfloor[p1y * gw + p1x] != T_GOAL &&
                Reachable(player_x, player_y, p1x, p1y))
            {
              gobjs[by * gw + bx] = O_NONE;
              gobjs[p1y * gw + p1x] = O_BOX;
              player_x = p2x;
              player_y = p2y;
              boxes_on_goal--;
              moved = TRUE;
              progress = TRUE;
            }
          }
        }
  }

  PlayerReloc;
}

U0 LoadLevel(I64 idx)
{
  I64 guard = 0;
  GenLevel(idx, 0);
  while ((boxes_on_goal > 0 || gfloor[player_y * gw + player_x] == T_GOAL) &&
      guard < 24)
  {
    guard++;
    GenLevel(idx, guard);
  }
}

U0 DrawCell(CDC *dc, I64 px, I64 py, I64 gx, I64 gy)
{
  I64 ft = GF(gx, gy);
  I64 ob = GO(gx, gy);
  Bool is_player = (gx == player_x && gy == player_y);
  I64 cx;

  if (ft == T_WALL)
  {
    dc->color = DKGRAY;
    GrRect(dc, px, py, CELL, CELL);
    dc->color = LTGRAY;
    GrRect(dc, px, py, CELL - 1, 2);
    GrRect(dc, px, py, 2, CELL - 1);
    dc->color = BLACK;
    GrRect(dc, px + CELL - 2, py, 2, CELL);
    GrRect(dc, px, py + CELL - 2, CELL, 2);
    return;
  }

  dc->color = BLACK;
  GrRect(dc, px, py, CELL, CELL);
  dc->color = DKGRAY;
  GrRect(dc, px, py, CELL, 1);
  GrRect(dc, px, py, 1, CELL);

  if (ft == T_GOAL && ob != O_BOX && !is_player)
  {
    dc->color = BROWN;
    GrRect(dc, px + CELL / 2 - 1, py + 5, 2, CELL - 10);
    GrRect(dc, px + 5, py + CELL / 2 - 1, CELL - 10, 2);
  }

  if (ob == O_BOX)
  {
    if (ft == T_GOAL)
    {
      dc->color = LTGREEN;
      GrRect(dc, px + 2, py + 2, CELL - 4, CELL - 4);
      dc->color = WHITE;
      GrRect(dc, px + 4, py + 4, CELL - 8, 2);
      GrRect(dc, px + 4, py + 4, 2, CELL - 8);
      dc->color = LTGREEN;
      GrRect(dc, px + 6, py + 6, CELL - 12, CELL - 12);
      dc->color = BLACK;
      GrRect(dc, px + CELL/2 - 1, py + 8, 2, CELL - 16);
      GrRect(dc, px + 8, py + CELL/2 - 1, CELL - 16, 2);
    }
    else
    {
      dc->color = BROWN;
      GrRect(dc, px + 2, py + 2, CELL - 4, CELL - 4);
      dc->color = YELLOW;
      GrRect(dc, px + 4, py + 4, CELL - 8, 2);
      GrRect(dc, px + 4, py + 4, 2, CELL - 8);
      dc->color = DKGRAY;
      GrRect(dc, px + CELL - 6, py + 4, 2, CELL - 8);
      GrRect(dc, px + 4, py + CELL - 6, CELL - 8, 2);
      dc->color = BROWN;
      GrRect(dc, px + 6, py + 6, CELL - 12, CELL - 12);
    }
    return;
  }

  if (is_player)
  {
    cx = px + CELL / 2;
    dc->color = YELLOW;
    GrRect(dc, cx - 4, py + 3, 8, 7);
    dc->color = LTBLUE;
    GrRect(dc, cx - 5, py + 10, 10, 9);
    GrRect(dc, cx - 8, py + 11, 3, 5);
    GrRect(dc, cx + 5, py + 11, 3, 5);
    GrRect(dc, cx - 5, py + 19, 4, 8);
    GrRect(dc, cx + 1, py + 19, 4, 8);
    if (ft == T_GOAL)
    {
      dc->color = BROWN;
      GrRect(dc, cx - 1, py + 28, 2, 4);
    }
  }
}

U0 DrawIt(CTask *task, CDC *dc)
{
  I64 r, c, ox, oy, cy;
  I64 bx, by;
  no_warn task;

  dc->color = BLACK;
  GrRect(dc, 0, 0, GR_WIDTH, GR_HEIGHT);

  dc->color = DKGRAY;
  GrRect(dc, PLAY_X, PLAY_Y, PLAY_W, PLAY_H);

  ox = PLAY_X + (PLAY_W - gw * CELL) / 2;
  oy = PLAY_Y + (PLAY_H - gh * CELL) / 2;

  for (r = 0; r < gh; r++)
    for (c = 0; c < gw; c++)
      DrawCell(dc, ox + c * CELL, oy + r * CELL, c, r);

  dc->color = DKGRAY;
  GrRect(dc, PANEL_X - 4, PANEL_Y - 4, GR_WIDTH - PANEL_X + 4, PLAY_H + 8);

  dc->color = LTGREEN;
  GrPrint(dc, PANEL_X, PANEL_Y, "SOKOBAN");

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, PANEL_Y + 20, "Level:");
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, PANEL_Y + 30, "%d", cur_level + 1);

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, PANEL_Y + 50, "Boxes:");
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, PANEL_Y + 60, "%d / %d", boxes_on_goal, total_goals);

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, PANEL_Y + 80, "Moves:");
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, PANEL_Y + 90, "%d", moves);

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, PANEL_Y + 110, "Pushes:");
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, PANEL_Y + 120, "%d", pushes);

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, PANEL_Y + 140, "Undos left:");
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, PANEL_Y + 150, "%d", undo_top);

  cy = PANEL_Y + 185;
  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Arrows:move");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "U: undo");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "R: restart");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "N: next lv");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "P: prev lv");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "ESC: quit");

  cy = PANEL_Y + 295;
  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Legend:");
  cy += 14;

  dc->color = BROWN;
  GrRect(dc, PANEL_X, cy, 14, 14);
  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X + 18, cy + 2, "Box");
  cy += 18;

  dc->color = BLACK;
  GrRect(dc, PANEL_X, cy, 14, 14);
  dc->color = BROWN;
  GrRect(dc, PANEL_X + 6, cy + 2, 2, 10);
  GrRect(dc, PANEL_X + 2, cy + 6, 10, 2);
  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X + 18, cy + 2, "Goal");
  cy += 18;

  dc->color = LTGREEN;
  GrRect(dc, PANEL_X, cy, 14, 14);
  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X + 18, cy + 2, "Done");

  if (level_done)
  {
    bx = PLAY_X + PLAY_W / 2 - 120;
    by = PLAY_Y + PLAY_H / 2 - 24;
    dc->color = DKGRAY;
    GrRect(dc, bx, by, 240, 48);
    dc->color = LTGRAY;
    GrRect(dc, bx + 1, by + 1, 238, 46);
    dc->color = LTGREEN;
    GrPrint(dc, bx + 50, by + 8, "LEVEL CLEAR!");
    dc->color = WHITE;
    GrPrint(dc, bx + 20, by + 26, "N=next  R=retry  ESC=quit");
  }
}

Bool TryMove(I64 dx, I64 dy)
{
  I64 nx = player_x + dx;
  I64 ny = player_y + dy;
  I64 nnx = nx + dx;
  I64 nny = ny + dy;
  I64 ft, nft, ob;

  if (nx < 0 || nx >= gw || ny < 0 || ny >= gh) return FALSE;
  ft = GF(nx, ny);
  if (ft == T_WALL) return FALSE;

  ob = GO(nx, ny);

  if (ob == O_BOX)
  {
    if (nnx < 0 || nnx >= gw || nny < 0 || nny >= gh) return FALSE;
    nft = GF(nnx, nny);
    if (nft == T_WALL) return FALSE;
    if (GO(nnx, nny) == O_BOX) return FALSE;

    if (undo_top < UNDO_MAX)
    {
      undo_px[undo_top] = player_x;
      undo_py[undo_top] = player_y;
      undo_bx[undo_top] = nx;
      undo_by[undo_top] = ny;
      undo_top++;
    }
    if (GF(nx, ny) == T_GOAL) boxes_on_goal--;
    if (GF(nnx, nny) == T_GOAL) boxes_on_goal++;
    SetGO(nx, ny, O_NONE);
    SetGO(nnx, nny, O_BOX);
    pushes++;
  }
  else
  {
    if (undo_top < UNDO_MAX)
    {
      undo_px[undo_top] = player_x;
      undo_py[undo_top] = player_y;
      undo_bx[undo_top] = -1;
      undo_by[undo_top] = -1;
      undo_top++;
    }
  }

  player_x = nx;
  player_y = ny;
  moves++;

  if (total_goals > 0 && boxes_on_goal == total_goals)
    level_done = TRUE;

  return TRUE;
}

U0 Undo()
{
  I64 bx, by, nbx, nby;
  if (undo_top <= 0) return;
  undo_top--;

  player_x = undo_px[undo_top];
  player_y = undo_py[undo_top];
  moves--;

  bx = undo_bx[undo_top];
  by = undo_by[undo_top];
  if (bx >= 0)
  {
    nbx = bx + (bx - player_x);
    nby = by + (by - player_y);
    if (GF(nbx, nby) == T_GOAL) boxes_on_goal--;
    if (GF(bx, by) == T_GOAL) boxes_on_goal++;
    SetGO(nbx, nby, O_NONE);
    SetGO(bx, by, O_BOX);
    pushes--;
  }

  level_done = FALSE;
}

U0 Sokoban()
{
  I64 arg1, arg2;

  ArrayZero(gfloor, MAX_GH * MAX_GW);
  ArrayZero(gobjs, MAX_GH * MAX_GW);
  ArrayZero(gvisit, MAX_GH * MAX_GW);
  ArrayZero(stk_x, MAX_GH * MAX_GW);
  ArrayZero(stk_y, MAX_GH * MAX_GW);
  ArrayZero(undo_px, UNDO_MAX);
  ArrayZero(undo_py, UNDO_MAX);
  ArrayZero(undo_bx, UNDO_MAX);
  ArrayZero(undo_by, UNDO_MAX);

  g_seed = RandI64;

  SettingsPush;
  Fs->text_attr = BLACK << 4 + WHITE;
  MenuPush(
      "File {"
      "  Exit(,CH_ESC);"
      "}"
      "Game {"
      "  Undo(,'U');"
      "  Restart(,'R');"
      "  Next(,'N');"
      "  Prev(,'P');"
      "}"
  );
  WinBorder;
  WinMax;
  DocCursor;
  DocClear;
  AutoComplete;
  Type("Sokoban.DD");
  "\n$$FG,14$$Press any key to start...$$FG$$\n";
  arg1 = GetKey;
  DocClear;
  cur_level = 0;
  LoadLevel(0);
  Fs->draw_it = &DrawIt;
  running = TRUE;
  try
  {
    while (running)
    {
      switch (ScanMsg(&arg1, &arg2, 1 << MSG_KEY_DOWN))
      {
      case MSG_KEY_DOWN:
        if (arg1 == CH_ESC || arg1 == CH_SHIFT_ESC)
          goto sok_done;
        if (arg1 == 'U' || arg1 == 'u')
        {
          Undo;
          break;
        }
        if (arg1 == 'R' || arg1 == 'r')
        {
          LoadLevel(cur_level);
          break;
        }
        if (arg1 == 'N' || arg1 == 'n')
        {
          cur_level++;
          LoadLevel(cur_level);
          break;
        }
        if (arg1 == 'P' || arg1 == 'p')
        {
          if (cur_level > 0)
          {
            cur_level--;
            LoadLevel(cur_level);
          }
          break;
        }
        if (!level_done)
        {
          switch (arg2.u8[0])
          {
          case SC_CURSOR_UP:
            TryMove(0, -1);
            break;
          case SC_CURSOR_DOWN:
            TryMove(0, 1);
            break;
          case SC_CURSOR_LEFT:
            TryMove(-1, 0);
            break;
          case SC_CURSOR_RIGHT:
            TryMove(1, 0);
            break;
          }
        }
        else
        {
          switch (arg2.u8[0])
          {
          case SC_CURSOR_UP:
          case SC_CURSOR_DOWN:
          case SC_CURSOR_LEFT:
          case SC_CURSOR_RIGHT:
            cur_level++;
            LoadLevel(cur_level);
            break;
          }
        }
        break;
      }
      Sleep(16);
    }
sok_done:
    ;
  }
  catch
    PutExcept;

  Fs->draw_it = NULL;
  MenuPop;
  SettingsPop;
  DocClear;
}
