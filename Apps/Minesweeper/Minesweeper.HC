
#define MAX_GW   20
#define MAX_GH   16
#define QSIZE    (MAX_GW * MAX_GH)

#define PLAY_X   20
#define PLAY_Y   20
#define PLAY_W   560
#define PLAY_H   440
#define PANEL_X  582
#define PANEL_Y   20

Bool mine_grid[MAX_GH * MAX_GW];
Bool grid_rev[MAX_GH * MAX_GW];
Bool grid_flag[MAX_GH * MAX_GW];
U8 grid_adj[MAX_GH * MAX_GW];

I64 gw = 0, gh = 0, mine_count = 0, cs = 0;
I64 cur_x = 0, cur_y = 0;
I64 need_rev = 0;
I64 done_rev = 0;
I64 flags_placed = 0;
Bool first_click = FALSE;
Bool game_over = FALSE, game_won = FALSE, running = FALSE;
I64 diff = 0;
F64 start_time = 0.0;
I64 ex = 0, ey = 0;
I64 ms_best[3] = {0, 0, 0};
RegDft("TinkerOS/Minesweeper","ms_best[0]=0; ms_best[1]=0; ms_best[2]=0;\n");
RegExe("TinkerOS/Minesweeper");

I64 qx[QSIZE], qy[QSIZE];

I64 diff_gw[3]={9, 16, 20};
I64 diff_gh[3]={9, 16, 16};
I64 diff_mines[3]={10, 40, 70};
I64 diff_cs[3]={36, 26, 26};

U8 num_col[9]={0, LTBLUE, LTGREEN, LTRED, 1, 4, LTCYAN, 0, DKGRAY};

U0 InitGame()
{
  I64 i;
  gw = diff_gw[diff];
  gh = diff_gh[diff];
  mine_count = diff_mines[diff];
  cs = diff_cs[diff];
  for (i = 0; i < gw * gh; i++)
  {
    mine_grid[i] = FALSE;
    grid_rev[i] = FALSE;
    grid_flag[i] = FALSE;
    grid_adj[i] = 0;
  }
  cur_x = gw / 2;
  cur_y = gh / 2;
  need_rev = gw * gh - mine_count;
  done_rev = 0;
  flags_placed = 0;
  first_click = TRUE;
  game_over = FALSE;
  game_won = FALSE;
  ex = -1;
  ey = -1;
  start_time = 0.0;
}

U0 PlaceMines(I64 ax, I64 ay)
{
  I64 x, y, placed, dx, dy, cnt;
  placed = 0;
  while (placed < mine_count)
  {
    x = RandU16 % gw;
    y = RandU16 % gh;
    if (mine_grid[y * gw + x]) goto msw_place_next;
    if (x >= ax - 1 && x <= ax + 1 && y >= ay - 1 && y <= ay + 1) goto msw_place_next;
    mine_grid[y * gw + x] = TRUE;
    placed++;
msw_place_next:
    ;
  }
  for (y = 0; y < gh; y++)
    for (x = 0; x < gw; x++)
    {
      cnt = 0;
      for (dy = -1; dy <= 1; dy++)
        for (dx = -1; dx <= 1; dx++)
          if (x+dx >= 0 && x+dx < gw && y+dy >= 0 && y+dy < gh)
            if (mine_grid[(y+dy)*gw+(x+dx)])
              cnt++;
      grid_adj[y * gw + x] = cnt;
    }
}

U0 RevealFlood(I64 sx, I64 sy)
{
  I64 head = 0, tail = 0;
  I64 x, y, nx, ny, dx, dy;

  if (grid_rev[sy*gw+sx] || grid_flag[sy*gw+sx] || mine_grid[sy*gw+sx]) return;
  grid_rev[sy*gw+sx] = TRUE;
  done_rev++;
  qx[tail] = sx;
  qy[tail] = sy;
  tail++;

  while (head < tail)
  {
    x = qx[head];
    y = qy[head];
    head++;
    if (grid_adj[y*gw+x] != 0) goto msw_bfs_next;
    for (dy = -1; dy <= 1; dy++)
      for (dx = -1; dx <= 1; dx++)
      {
        if (!dx && !dy) goto msw_flood_inner;
        nx = x + dx;
        ny = y + dy;
        if (nx < 0 || nx >= gw || ny < 0 || ny >= gh) goto msw_flood_inner;
        if (grid_rev[ny*gw+nx] || grid_flag[ny*gw+nx]
            || mine_grid[ny*gw+nx]) goto msw_flood_inner;
        grid_rev[ny*gw+nx] = TRUE;
        done_rev++;
        if (tail < QSIZE)
        {
          qx[tail] = nx;
          qy[tail] = ny;
          tail++;
        }
msw_flood_inner:
        ;
      }
msw_bfs_next:
    ;
  }
}

U0 RevealAllMines()
{
  I64 i;
  for (i = 0; i < gw * gh; i++)
    if (mine_grid[i] && !grid_rev[i])
      grid_rev[i] = TRUE;
}

U0 TryReveal(I64 x, I64 y)
{
  I64 dx, dy, nx, ny, adj_flags;
  if (game_over || game_won) return;
  if (grid_flag[y*gw+x]) return;

  if (first_click)
  {
    PlaceMines(x, y);
    first_click = FALSE;
    start_time = tS;
  }

  if (grid_rev[y*gw+x])
  {
    if (grid_adj[y*gw+x] == 0) return;
    adj_flags = 0;
    for (dy = -1; dy <= 1; dy++)
      for (dx = -1; dx <= 1; dx++)
      {
        nx = x + dx;
        ny = y + dy;
        if (nx < 0 || nx >= gw || ny < 0 || ny >= gh) goto msw_adj_next;
        if (grid_flag[ny*gw+nx]) adj_flags++;
msw_adj_next:
        ;
      }
    if (adj_flags != grid_adj[y*gw+x]) return;
    for (dy = -1; dy <= 1; dy++)
      for (dx = -1; dx <= 1; dx++)
      {
        if (!dx && !dy) goto msw_chord_next;
        nx = x + dx;
        ny = y + dy;
        if (nx < 0 || nx >= gw || ny < 0 || ny >= gh) goto msw_chord_next;
        if (grid_flag[ny*gw+nx] || grid_rev[ny*gw+nx]) goto msw_chord_next;
        if (mine_grid[ny*gw+nx])
        {
          grid_rev[ny*gw+nx] = TRUE;
          ex = nx;
          ey = ny;
          game_over = TRUE;
          RevealAllMines;
          return;
        }
        RevealFlood(nx, ny);
msw_chord_next:
        ;
      }
    if (done_rev >= need_rev) game_won = TRUE;
    return;
  }

  if (mine_grid[y*gw+x])
  {
    grid_rev[y*gw+x] = TRUE;
    ex = x;
    ey = y;
    game_over = TRUE;
    RevealAllMines;
    return;
  }

  RevealFlood(x, y);
  if (done_rev >= need_rev) game_won = TRUE;
}

U0 TryFlag(I64 x, I64 y)
{
  if (game_over || game_won || grid_rev[y*gw+x]) return;
  if (grid_flag[y*gw+x])
  {
    grid_flag[y*gw+x] = FALSE;
    flags_placed--;
  }
  else
  {
    grid_flag[y*gw+x] = TRUE;
    flags_placed++;
  }
}

Bool MsHitGrid(I64 px, I64 py, I64 *gx, I64 *gy)
{
  I64 ox = PLAY_X + (PLAY_W - gw * cs) / 2;
  I64 oy = PLAY_Y + (PLAY_H - gh * cs) / 2;
  I64 col, row;
  if (px < ox || py < oy) return FALSE;
  col = (px - ox) / cs;
  row = (py - oy) / cs;
  if (col >= gw || row >= gh) return FALSE;
  *gx = col;
  *gy = row;
  return TRUE;
}

U0 DoReveal(I64 x, I64 y)
{
  Bool was_ended = game_over || game_won;
  TryReveal(x, y);
  if (!was_ended && (game_over || game_won) && !first_click)
  {
    start_time = tS - start_time;
    if (game_won && (ms_best[diff]==0 || ToI64(start_time)<ms_best[diff]))
      ms_best[diff] = ToI64(start_time);
  }
}

U0 DrawMine(CDC *dc, I64 px, I64 py, U8 col)
{
  I64 cx = px + cs / 2;
  I64 cy = py + cs / 2;
  I64 r = cs / 7 + 1;
  dc->color = col;
  GrRect(dc, cx - r, cy - r, r*2, r*2);
  GrRect(dc, cx - 1, py + 2, 2, cs - 4);
  GrRect(dc, px + 2, cy - 1, cs-4, 2);
  GrRect(dc, cx - r - 1, cy - r - 1, 2, 2);
  GrRect(dc, cx + r - 1, cy - r - 1, 2, 2);
  GrRect(dc, cx - r - 1, cy + r - 1, 2, 2);
  GrRect(dc, cx + r - 1, cy + r - 1, 2, 2);
  dc->color = WHITE;
  GrRect(dc, cx - r + 1, cy - r + 1, 2, 2);
}

U0 DrawFlag(CDC *dc, I64 px, I64 py)
{
  I64 cx = px + cs / 2;
  I64 fp = py + 4;
  dc->color = LTRED;
  GrRect(dc, cx - 1, fp, cs/3, cs/4 + 1);
  GrRect(dc, cx - 1, fp + cs/4, cs/3 - 2, cs/5);
  dc->color = BLACK;
  GrRect(dc, cx - 1, fp, 2, cs - 8);
  GrRect(dc, cx - cs/4, py + cs - 5, cs/2, 3);
}

U0 DrawCell(CDC *dc, I64 px, I64 py, I64 x, I64 y)
{
  I64 idx = y * gw + x;
  Bool rev = grid_rev[idx];
  Bool flag = grid_flag[idx];
  Bool mine = mine_grid[idx];
  I64 cnt = grid_adj[idx];
  Bool cursor = (x == cur_x && y == cur_y);
  I64 mine_col;

  if (!rev)
  {
    dc->color = LTGRAY;
    GrRect(dc, px, py, cs, cs);
    if (cursor)
    {
      dc->color = WHITE;
      GrRect(dc, px, py, cs, 2);
      GrRect(dc, px, py, 2, cs);
      GrRect(dc, px+cs-2, py, 2, cs);
      GrRect(dc, px, py+cs-2, cs, 2);
    }
    else
    {
      dc->color = WHITE;
      GrRect(dc, px, py, cs-1, 2);
      GrRect(dc, px, py, 2, cs-1);
      dc->color = DKGRAY;
      GrRect(dc, px+cs-2, py, 2, cs);
      GrRect(dc, px, py+cs-2, cs, 2);
    }
    if (flag)
      DrawFlag(dc, px, py);
    return;
  }

  if (mine && x == ex && y == ey)
    dc->color = LTRED;
  else
    dc->color = DKGRAY;
  GrRect(dc, px, py, cs, cs);
  dc->color = BLACK;
  GrRect(dc, px, py, cs, 1);
  GrRect(dc, px, py, 1, cs);

  if (mine)
  {
    if (x == ex && y == ey) mine_col = LTRED;
    else mine_col = BLACK;
    DrawMine(dc, px, py, mine_col);
    if (flag)
    {
      dc->color = LTRED;
      GrRect(dc, px+2, py+2, cs-4, 2);
      GrRect(dc, px+2, py+cs-4, cs-4, 2);
    }
  }
  else if (flag && game_over)
  {
    dc->color = LTRED;
    GrRect(dc, px+3, py+3, cs-6, 2);
    GrRect(dc, px+3, py+cs-5, cs-6, 2);
    GrRect(dc, px+3, py+3, 2, cs-6);
    GrRect(dc, px+cs-5, py+3, 2, cs-6);
  }
  else if (cnt > 0)
  {
    dc->color = num_col[cnt];
    GrPrint(dc, px + cs/2 - 4, py + cs/2 - 5, "%d", cnt);
  }
}

U0 DrawIt(CTask *task, CDC *dc)
{
  I64 r, c, ox, oy, cy, elapsed, mines_left, bx, by;
  no_warn task;

  dc->color = BLACK;
  GrRect(dc, 0, 0, GR_WIDTH, GR_HEIGHT);

  dc->color = DKGRAY;
  GrRect(dc, PLAY_X, PLAY_Y, PLAY_W, PLAY_H);

  ox = PLAY_X + (PLAY_W - gw * cs) / 2;
  oy = PLAY_Y + (PLAY_H - gh * cs) / 2;

  for (r = 0; r < gh; r++)
    for (c = 0; c < gw; c++)
      DrawCell(dc, ox + c * cs, oy + r * cs, c, r);

  dc->color = BLACK;
  GrRect(dc, ox + gw * cs, oy, 1, gh * cs + 1);
  GrRect(dc, ox, oy + gh * cs, gw * cs + 1, 1);

  dc->color = DKGRAY;
  GrRect(dc, PANEL_X - 4, PANEL_Y - 4, 58, PLAY_H + 8);

  cy = PANEL_Y;
  dc->color = LTGREEN;
  GrPrint(dc, PANEL_X, cy, "MINE");
  cy += 10;
  GrPrint(dc, PANEL_X, cy, "SWEEP");
  cy += 16;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Mode:");
  cy += 10;
  dc->color = WHITE;
  if (diff == 0) GrPrint(dc, PANEL_X, cy, "Easy");
  else if (diff == 1) GrPrint(dc, PANEL_X, cy, "Med");
  else GrPrint(dc, PANEL_X, cy, "Hard");
  cy += 16;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Mines:");
  cy += 10;
  mines_left = mine_count - flags_placed;
  if (mines_left < 0) dc->color = LTRED;
  else dc->color = WHITE;
  GrPrint(dc, PANEL_X, cy, "%d", mines_left);
  cy += 16;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Time:");
  cy += 10;
  if (first_click)
    elapsed = 0;
  else if (game_over || game_won)
    elapsed = ToI64(start_time);
  else
    elapsed = ToI64(tS - start_time);
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, cy, "%d", elapsed);
  cy += 16;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Best:");
  cy += 10;
  dc->color = CYAN;
  if (ms_best[diff] > 0)
    GrPrint(dc, PANEL_X, cy, "%d", ms_best[diff]);
  else
    GrPrint(dc, PANEL_X, cy, "--");
  cy += 16;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Flags:");
  cy += 10;
  dc->color = WHITE;
  GrPrint(dc, PANEL_X, cy, "%d", flags_placed);
  cy += 20;

  dc->color = LTGRAY;
  GrPrint(dc, PANEL_X, cy, "Arw:mv");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "Sp:rev");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "F:flag");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "D:diff");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "R:new");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "ESC:qt");
  cy += 16;
  GrPrint(dc, PANEL_X, cy, "LC:rev");
  cy += 12;
  GrPrint(dc, PANEL_X, cy, "RC:flg");

  if (game_won)
  {
    bx = PLAY_X + PLAY_W/2 - 90;
    by = PLAY_Y + PLAY_H/2 - 20;
    dc->color = DKGRAY;
    GrRect(dc, bx, by, 180, 40);
    dc->color = LTGRAY;
    GrRect(dc, bx+1, by+1, 178, 38);
    dc->color = LTGREEN;
    GrPrint(dc, bx+30, by+8, "YOU WIN!");
    dc->color = WHITE;
    GrPrint(dc, bx+14, by+24, "R=new  ESC=quit");
  }
  else if (game_over)
  {
    bx = PLAY_X + PLAY_W/2 - 90;
    by = PLAY_Y + PLAY_H/2 - 20;
    dc->color = DKGRAY;
    GrRect(dc, bx, by, 180, 40);
    dc->color = LTGRAY;
    GrRect(dc, bx+1, by+1, 178, 38);
    dc->color = LTRED;
    GrPrint(dc, bx+20, by+8, "BOOM! GAME OVER");
    dc->color = WHITE;
    GrPrint(dc, bx+14, by+24, "R=new  ESC=quit");
  }
}

U0 Minesweeper()
{
  I64 arg1, arg2;

  ArrayZero(mine_grid, MAX_GH * MAX_GW);
  ArrayZero(grid_rev, MAX_GH * MAX_GW);
  ArrayZero(grid_flag, MAX_GH * MAX_GW);
  ArrayZero(grid_adj, MAX_GH * MAX_GW);
  ArrayZero(qx, QSIZE);
  ArrayZero(qy, QSIZE);

  diff = 0;
  InitGame;
  SettingsPush;
  Fs->text_attr = BLACK << 4 + WHITE;
  MenuPush(
      "File {"
      "  Exit(,CH_ESC);"
      "}"
      "Game {"
      "  Reveal(,' ');"
      "  Flag(,'F');"
      "  Restart(,'R');"
      "  Difficulty(,'D');"
      "}"
  );
  WinBorder;
  WinMax;
  DocCursor;
  DocClear;
  AutoComplete;
  Type("Minesweeper.DD");
  "\n$$FG,14$$Press any key to start...$$FG$$\n";
  arg1 = GetKey;
  DocClear;
  Fs->draw_it = &DrawIt;
  running = TRUE;
  try
  {
    while (running)
    {
      switch (ScanMsg(&arg1, &arg2,
              (1 << MSG_KEY_DOWN) | (1 << MSG_MS_L_DOWN) | (1 << MSG_MS_R_DOWN)))
      {
      case MSG_MS_L_DOWN:
        if (!game_over && !game_won)
        {
          I64 mx, my;
          if (MsHitGrid(arg1, arg2, &mx, &my))
          {
            cur_x = mx;
            cur_y = my;
            DoReveal(mx, my);
          }
        }
        break;
      case MSG_MS_R_DOWN:
        if (!game_over && !game_won)
        {
          if (MsHitGrid(arg1, arg2, &mx, &my))
          {
            cur_x = mx;
            cur_y = my;
            TryFlag(mx, my);
          }
        }
        break;
      case MSG_KEY_DOWN:
        if (arg1 == CH_ESC || arg1 == CH_SHIFT_ESC)
          goto msw_done;
        if (arg1 == 'R' || arg1 == 'r')
        {
          InitGame;
          break;
        }
        if (arg1 == 'D' || arg1 == 'd')
        {
          diff = (diff + 1) % 3;
          InitGame;
          break;
        }
        if (arg1 == 'F' || arg1 == 'f')
        {
          TryFlag(cur_x, cur_y);
          break;
        }
        if (arg1 == ' ' || arg1 == '\n')
        {
          DoReveal(cur_x, cur_y);
          break;
        }
        switch (arg2.u8[0])
        {
        case SC_CURSOR_UP:
          if (cur_y > 0) cur_y--;
          break;
        case SC_CURSOR_DOWN:
          if (cur_y < gh - 1) cur_y++;
          break;
        case SC_CURSOR_LEFT:
          if (cur_x > 0) cur_x--;
          break;
        case SC_CURSOR_RIGHT:
          if (cur_x < gw - 1) cur_x++;
          break;
        }
        break;
      }
      Sleep(16);
    }
msw_done:
    ;
  }
  catch
    PutExcept;

  Fs->draw_it = NULL;
  RegWrite("TinkerOS/Minesweeper","ms_best[0]=%d; ms_best[1]=%d; ms_best[2]=%d;\n",
      ms_best[0], ms_best[1], ms_best[2]);
  MenuPop;
  SettingsPop;
  DocClear;
}
