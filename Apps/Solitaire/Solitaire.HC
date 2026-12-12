
#include "::/Demo/Games/Cards/Cards"


#define SOL_CARD_W       56
#define SOL_CARD_H       78
#define SOL_TAB_X0       10
#define SOL_TAB_STEP     90
#define SOL_STOCK_X      SOL_TAB_X0
#define SOL_STOCK_Y      10
#define SOL_WASTE_X      (SOL_TAB_X0 + SOL_TAB_STEP)
#define SOL_WASTE_Y      10
#define SOL_FOUND_Y      10
#define SOL_FOUND_X0     (SOL_TAB_X0 + 3 * SOL_TAB_STEP)
#define SOL_FOUND_STEP   SOL_TAB_STEP
#define SOL_TAB_Y       104
#define SOL_FD_VSTEP      8
#define SOL_FU_VSTEP     18

#define SOL_PID_NONE    -1
#define SOL_PID_STOCK  100
#define SOL_PID_WASTE  101
#define SOL_PID_FOUND0 200
#define SOL_PID_TAB0   300

#define SOL_MAX_FLY     24
#define SOL_SUBSTEPS     2
#define SOL_GRAV        0.55
#define SOL_BOUNCE      0.80


class CSolPile
{
  CCard cards[52];
  I64 n;
  I64 n_up;
};

class CSolFly
{
  CCard card;
  F64 x, y;
  F64 vx, vy;
  Bool active;
};

CSolPile g_sol_stock;
CSolPile g_sol_waste;
CSolPile g_sol_found[4];
CSolPile g_sol_tab[7];

Bool g_sol_won = FALSE;
Bool g_sol_autocomplete = FALSE;
I64 g_sol_moves = 0;

Bool g_sol_drag = FALSE;
I64 g_sol_drag_pid = 0;
I64 g_sol_drag_idx = 0;
I64 g_sol_drag_n = 0;
CCard g_sol_drag_cards[52];
I64 g_sol_grab_dx = 0;
I64 g_sol_grab_dy = 0;
I64 g_sol_mx = 0, g_sol_my = 0;

Bool g_sol_anim = FALSE;
CDC *g_sol_canvas = NULL;
I64 g_sol_anim_found = 0;
I64 g_sol_anim_timer = 0;
CSolFly g_sol_fly[SOL_MAX_FLY];


U0 SolPileClear(CSolPile *p)
{
  p->n = 0;
  p->n_up = 0;
}

CCard *SolPileTop(CSolPile *p)
{
  if (p->n == 0) return NULL;
  return &p->cards[p->n - 1];
}

U0 SolPilePush(CSolPile *p, CCard *c, Bool face_up)
{
  ClassCpy(&p->cards[p->n], c);
  p->n++;
  if (face_up) p->n_up++;
}

U0 SolPilePop(CSolPile *p, CCard *out)
{
  ClassCpy(out, &p->cards[p->n - 1]);
  p->n--;
}

U0 SolTabFlip(CSolPile *p)
{
  if (p->n > 0 && p->n_up == 0)
    p->n_up = 1;
}

CSolPile *SolPileFromPid(I64 pid)
{
  if (pid == SOL_PID_WASTE) return &g_sol_waste;
  if (pid >= SOL_PID_FOUND0
      && pid <= SOL_PID_FOUND0 + 3) return &g_sol_found[pid - SOL_PID_FOUND0];
  if (pid >= SOL_PID_TAB0
      && pid <= SOL_PID_TAB0 + 6) return &g_sol_tab[pid - SOL_PID_TAB0];
  return NULL;
}


U0 SolResetAnim()
{
  if (g_sol_canvas)
  {
    g_sol_won = FALSE;
    g_sol_anim = FALSE;
    Refresh;
    DCDel(g_sol_canvas);
    g_sol_canvas = NULL;
  }
  g_sol_won = FALSE;
  g_sol_anim = FALSE;
}

U0 SolNewGame()
{
  CDeck deck;
  I64 i, col, row;
  CCard c;

  SolResetAnim;

  SolPileClear(&g_sol_stock);
  SolPileClear(&g_sol_waste);
  for (i = 0; i < 4; i++) SolPileClear(&g_sol_found[i]);
  for (i = 0; i < 7; i++) SolPileClear(&g_sol_tab[i]);

  DeckInit(&deck, 1);
  DeckShuffle(&deck);

  for (col = 0; col < 7; col++)
    for (row = 0; row <= col; row++)
    {
      DeckDeal(&deck, &c);
      SolPilePush(&g_sol_tab[col], &c, row == col);
    }

  while (DeckDeal(&deck, &c))
    SolPilePush(&g_sol_stock, &c, FALSE);

  g_sol_drag = FALSE;
  g_sol_won = FALSE;
  g_sol_autocomplete = FALSE;
  g_sol_moves = 0;
  g_sol_mx = GR_WIDTH / 2;
  g_sol_my = GR_HEIGHT / 2;
}


Bool SolIsRed(CCard *c)
{
  return c->suit == SUIT_HEARTS || c->suit == SUIT_DIAMONDS;
}

Bool SolCanGoOnFound(CCard *c, CSolPile *f)
{
  CCard *top;
  if (f->n == 0) return c->rank == RANK_ACE;
  top = SolPileTop(f);
  return top->suit == c->suit && c->rank == top->rank + 1;
}

Bool SolCanGoOnTab(CCard *c, CSolPile *t)
{
  CCard *top;
  if (t->n == 0) return c->rank == RANK_KING;
  if (t->n_up == 0) return FALSE;
  top = SolPileTop(t);
  if (SolIsRed(c) == SolIsRed(top)) return FALSE;
  return c->rank == top->rank - 1;
}

Bool SolIsValidRun(CSolPile *p, I64 idx)
{
  I64 i;
  for (i = idx; i < p->n - 1; i++)
  {
    if (SolIsRed(&p->cards[i]) == SolIsRed(&p->cards[i + 1])) return FALSE;
    if (p->cards[i].rank != p->cards[i + 1].rank + 1) return FALSE;
  }
  return TRUE;
}

Bool SolCheckWin()
{
  I64 i;
  for (i = 0; i < 4; i++)
    if (g_sol_found[i].n != 13) return FALSE;
  return TRUE;
}

U0 SolMoveRun(CSolPile *src, I64 idx, I64 n, CSolPile *dst)
{
  I64 i;
  CCard tmp[52];
  for (i = 0; i < n; i++)
    ClassCpy(&tmp[i], &src->cards[idx + i]);
  src->n -= n;
  src->n_up -= n;
  if (src->n_up < 0) src->n_up = 0;
  SolTabFlip(src);
  for (i = 0; i < n; i++)
    SolPilePush(dst, &tmp[i], TRUE);
}

Bool SolTryAutoFound(CSolPile *from)
{
  I64 fi;
  if (from->n == 0 || from->n_up == 0) return FALSE;
  for (fi = 0; fi < 4; fi++)
    if (SolCanGoOnFound(SolPileTop(from), &g_sol_found[fi]))
    {
      SolMoveRun(from, from->n - 1, 1, &g_sol_found[fi]);
      g_sol_moves++;
      return TRUE;
    }
  return FALSE;
}

Bool SolCanAutoComplete()
{
  I64 i;
  if (g_sol_stock.n > 0) return FALSE;
  for (i = 0; i < 7; i++)
    if (g_sol_tab[i].n_up < g_sol_tab[i].n) return FALSE;
  return TRUE;
}

Bool SolAutoCompleteStep()
{
  I64 i;
  if (SolTryAutoFound(&g_sol_waste)) return TRUE;
  for (i = 0; i < 7; i++)
    if (SolTryAutoFound(&g_sol_tab[i])) return TRUE;
  return FALSE;
}


I64 SolTabX(I64 col)
{
  return SOL_TAB_X0 + col * SOL_TAB_STEP;
}
I64 SolFoundX(I64 fi)
{
  return SOL_FOUND_X0 + fi * SOL_FOUND_STEP;
}

I64 SolTabCardY(I64 col, I64 idx)
{
  I64 fd, y;
  fd = g_sol_tab[col].n - g_sol_tab[col].n_up;
  y = SOL_TAB_Y;
  if (idx < fd) return y + idx * SOL_FD_VSTEP;
  y += fd * SOL_FD_VSTEP;
  y += (idx - fd) * SOL_FU_VSTEP;
  return y;
}


I64 SolHitTest(I64 px, I64 py, I64 *out_idx)
{
  I64 col, fi, i, fd, cy, ncy, fx, tx;
  *out_idx = 0;

  if (px >= SOL_STOCK_X && px < SOL_STOCK_X + CARD_W &&
      py >= SOL_STOCK_Y && py < SOL_STOCK_Y + CARD_H)
    return SOL_PID_STOCK;

  if (px >= SOL_WASTE_X && px < SOL_WASTE_X + CARD_W &&
      py >= SOL_WASTE_Y && py < SOL_WASTE_Y + CARD_H)
    return SOL_PID_WASTE;

  for (fi = 0; fi < 4; fi++)
  {
    fx = SolFoundX(fi);
    if (px >= fx && px < fx + CARD_W &&
        py >= SOL_FOUND_Y && py < SOL_FOUND_Y + CARD_H)
      return SOL_PID_FOUND0 + fi;
  }

  for (col = 0; col < 7; col++)
  {
    tx = SolTabX(col);
    if (px < tx || px >= tx + CARD_W) goto sol_next_col;

    if (g_sol_tab[col].n == 0)
    {
      if (py >= SOL_TAB_Y && py < SOL_TAB_Y + CARD_H)
        return SOL_PID_TAB0 + col;
      goto sol_next_col;
    }

    fd = g_sol_tab[col].n - g_sol_tab[col].n_up;
    for (i = g_sol_tab[col].n - 1; i >= 0; i--)
    {
      cy = SolTabCardY(col, i);
      if (i < g_sol_tab[col].n - 1)
        ncy = SolTabCardY(col, i + 1);
      else
        ncy = cy + CARD_H;
      if (py >= cy && py < ncy)
      {
        if (i >= fd)
        {
          *out_idx = i;
          return SOL_PID_TAB0 + col;
        }
        break;
      }
    }
sol_next_col:
  }
  return SOL_PID_NONE;
}


U0 SolDrawBoard(CDC *dc)
{
  I64 col, fi, i, fx, tx, ty, fd, ndraw;

  dc->color = 2;
  GrRect(dc, 0, 0, GR_WIDTH, GR_HEIGHT);

  if (g_sol_stock.n > 0)
    DrawCardBack(dc, SOL_STOCK_X, SOL_STOCK_Y);
  else
  {
    DrawCardSlot(dc, SOL_STOCK_X, SOL_STOCK_Y);
    dc->color = DKGRAY;
    GrPrint(dc, SOL_STOCK_X + CARD_W / 2 - 12, SOL_STOCK_Y + CARD_H / 2 - 4, ">>>");
  }
  dc->color = WHITE;
  GrPrint(dc, SOL_STOCK_X + 2, SOL_STOCK_Y + CARD_H + 2, "%d", g_sol_stock.n);

  ndraw = g_sol_waste.n;
  if (g_sol_drag && g_sol_drag_pid == SOL_PID_WASTE) ndraw--;
  if (ndraw > 0)
    DrawCard(dc, SOL_WASTE_X, SOL_WASTE_Y, &g_sol_waste.cards[ndraw - 1]);
  else
    DrawCardSlot(dc, SOL_WASTE_X, SOL_WASTE_Y);

  dc->color = WHITE;
  GrPrint(dc, SOL_TAB_X0 + 2 * SOL_TAB_STEP, SOL_STOCK_Y + 6, "Moves:%d", g_sol_moves);

  for (fi = 0; fi < 4; fi++)
  {
    fx = SolFoundX(fi);
    ndraw = g_sol_found[fi].n;
    if (g_sol_drag && g_sol_drag_pid == SOL_PID_FOUND0 + fi) ndraw--;
    if (ndraw > 0)
      DrawCard(dc, fx, SOL_FOUND_Y, &g_sol_found[fi].cards[ndraw - 1]);
    else
    {
      DrawCardSlot(dc, fx, SOL_FOUND_Y);
      DrawSuitSymbol(dc, fx + CARD_W / 2, SOL_FOUND_Y + CARD_H / 2, fi, 8);
    }
    dc->color = WHITE;
    GrPrint(dc, fx + 4, SOL_FOUND_Y + CARD_H + 2, "%d/13", g_sol_found[fi].n);
  }

  for (col = 0; col < 7; col++)
  {
    tx = SolTabX(col);
    fd = g_sol_tab[col].n - g_sol_tab[col].n_up;
    ndraw = g_sol_tab[col].n;
    if (g_sol_drag && g_sol_drag_pid == SOL_PID_TAB0 + col)
      ndraw = g_sol_drag_idx;

    if (ndraw <= 0)
      DrawCardSlot(dc, tx, SOL_TAB_Y);
    else
      for (i = 0; i < ndraw; i++)
      {
        ty = SolTabCardY(col, i);
        if (i < fd)
          DrawCardBack(dc, tx, ty);
        else
          DrawCard(dc, tx, ty, &g_sol_tab[col].cards[i]);
      }
  }
}


I64 SolFindFreeFly()
{
  I64 i;
  for (i = 0; i < SOL_MAX_FLY; i++)
    if (!g_sol_fly[i].active) return i;
  return -1;
}

I64 SolActiveFlies()
{
  I64 i, n;
  n = 0;
  for (i = 0; i < SOL_MAX_FLY; i++)
    if (g_sol_fly[i].active) n++;
  return n;
}

U0 SolLaunchCard(I64 slot, I64 fi)
{
  I64 mag;
  SolPilePop(&g_sol_found[fi], &g_sol_fly[slot].card);
  g_sol_found[fi].n_up = g_sol_found[fi].n;
  g_sol_fly[slot].x = ToF64(SolFoundX(fi));
  g_sol_fly[slot].y = ToF64(SOL_FOUND_Y);
  mag = 2 + RandU16 % 8;
  if (RandU16 & 1)
    g_sol_fly[slot].vx = ToF64(mag);
  else
    g_sol_fly[slot].vx = ToF64(-mag);
  g_sol_fly[slot].vy = ToF64(-(RandU16 % 7) - 2);
  g_sol_fly[slot].active = TRUE;
}

U0 SolStartWin()
{
  I64 i;
  SolResetAnim;
  g_sol_won = TRUE;
  g_sol_anim = TRUE;
  g_sol_autocomplete = FALSE;
  g_sol_drag = FALSE;
  for (i = 0; i < SOL_MAX_FLY; i++)
    g_sol_fly[i].active = FALSE;
  g_sol_anim_found = 3;
  g_sol_anim_timer = 0;
  g_sol_canvas = DCNew(GR_WIDTH, GR_HEIGHT);
  SolDrawBoard(g_sol_canvas);
}

U0 SolWinStep()
{
  I64 i, s, fi, f2, slot, left;
  F64 floor;

  floor = ToF64(GR_HEIGHT);

  if (g_sol_anim_timer <= 0)
  {
    fi = -1;
    for (i = 0; i < 4; i++)
    {
      f2 = g_sol_anim_found + i;
      if (f2 >= 4) f2 -= 4;
      if (g_sol_found[f2].n > 0)
      {
        fi = f2;
        break;
      }
    }
    if (fi >= 0)
    {
      slot = SolFindFreeFly();
      if (slot >= 0)
      {
        SolLaunchCard(slot, fi);
        g_sol_anim_found = fi + 1;
        if (g_sol_anim_found >= 4) g_sol_anim_found = 0;
        g_sol_anim_timer = 3;
      }
    }
  }
  else
    g_sol_anim_timer--;

  for (i = 0; i < SOL_MAX_FLY; i++)
  {
    if (!g_sol_fly[i].active) goto sol_fly_next;
    for (s = 0; s < SOL_SUBSTEPS; s++)
    {
      g_sol_fly[i].vy += SOL_GRAV;
      g_sol_fly[i].x += g_sol_fly[i].vx;
      g_sol_fly[i].y += g_sol_fly[i].vy;
      if (g_sol_fly[i].y + CARD_H >= floor)
      {
        g_sol_fly[i].y = floor - CARD_H;
        g_sol_fly[i].vy = -g_sol_fly[i].vy * SOL_BOUNCE;
      }
      DrawCard(g_sol_canvas, ToI64(g_sol_fly[i].x), ToI64(g_sol_fly[i].y),
          &g_sol_fly[i].card);
      if (g_sol_fly[i].x + CARD_W < 0 || g_sol_fly[i].x > ToF64(GR_WIDTH))
      {
        g_sol_fly[i].active = FALSE;
        goto sol_fly_next;
      }
    }
sol_fly_next:
  }

  left = 0;
  for (i = 0; i < 4; i++) left += g_sol_found[i].n;
  if (left == 0 && SolActiveFlies == 0)
    g_sol_anim = FALSE;
}


U0 SolDeckClick()
{
  CCard c;
  if (g_sol_stock.n > 0)
  {
    SolPilePop(&g_sol_stock, &c);
    SolPilePush(&g_sol_waste, &c, TRUE);
  }
  else
    while (g_sol_waste.n > 0)
    {
      SolPilePop(&g_sol_waste, &c);
      SolPilePush(&g_sol_stock, &c, FALSE);
    }
}

U0 SolBeginDrag(I64 pid, I64 idx, I64 px, I64 py)
{
  I64 col, fi, i, n, fd, cx, cy;
  CSolPile *src;

  src = NULL;
  cx = 0;
  cy = 0;

  if (pid == SOL_PID_WASTE)
  {
    if (g_sol_waste.n == 0) return;
    src = &g_sol_waste;
    idx = g_sol_waste.n - 1;
    cx = SOL_WASTE_X;
    cy = SOL_WASTE_Y;
  }
  else if (pid >= SOL_PID_FOUND0 && pid <= SOL_PID_FOUND0 + 3)
  {
    fi = pid - SOL_PID_FOUND0;
    if (g_sol_found[fi].n == 0) return;
    src = &g_sol_found[fi];
    idx = g_sol_found[fi].n - 1;
    cx = SolFoundX(fi);
    cy = SOL_FOUND_Y;
  }
  else if (pid >= SOL_PID_TAB0 && pid <= SOL_PID_TAB0 + 6)
  {
    col = pid - SOL_PID_TAB0;
    if (g_sol_tab[col].n == 0) return;
    fd = g_sol_tab[col].n - g_sol_tab[col].n_up;
    if (idx < fd) return;
    if (!SolIsValidRun(&g_sol_tab[col], idx)) return;
    src = &g_sol_tab[col];
    cx = SolTabX(col);
    cy = SolTabCardY(col, idx);
  }

  if (!src) return;

  n = src->n - idx;
  for (i = 0; i < n; i++)
    ClassCpy(&g_sol_drag_cards[i], &src->cards[idx + i]);

  g_sol_drag = TRUE;
  g_sol_drag_pid = pid;
  g_sol_drag_idx = idx;
  g_sol_drag_n = n;
  g_sol_grab_dx = px - cx;
  g_sol_grab_dy = py - cy;
}

U0 SolEndDrag(I64 px, I64 py)
{
  I64 pid, idx, col, fi, n;
  CSolPile *src;
  CCard *base;
  Bool moved;

  if (!g_sol_drag) return;

  pid = SolHitTest(px, py, &idx);
  src = SolPileFromPid(g_sol_drag_pid);
  base = &g_sol_drag_cards[0];
  n = g_sol_drag_n;
  moved = FALSE;

  if (src)
  {
    if (pid >= SOL_PID_FOUND0 && pid <= SOL_PID_FOUND0 + 3 && n == 1)
    {
      fi = pid - SOL_PID_FOUND0;
      if (SolCanGoOnFound(base, &g_sol_found[fi]))
      {
        SolMoveRun(src, g_sol_drag_idx, n, &g_sol_found[fi]);
        moved = TRUE;
      }
    }
    else if (pid >= SOL_PID_TAB0 && pid <= SOL_PID_TAB0 + 6)
    {
      col = pid - SOL_PID_TAB0;
      if (&g_sol_tab[col] != src && SolCanGoOnTab(base, &g_sol_tab[col]))
      {
        SolMoveRun(src, g_sol_drag_idx, n, &g_sol_tab[col]);
        moved = TRUE;
      }
    }
  }

  g_sol_drag = FALSE;
  if (moved)
  {
    g_sol_moves++;
    if (SolCheckWin())
      SolStartWin;
    else if (SolCanAutoComplete())
      g_sol_autocomplete = TRUE;
  }
}

U0 SolAutoFoundAt(I64 px, I64 py)
{
  I64 pid, idx, col;
  Bool ok = FALSE;
  g_sol_drag = FALSE;
  pid = SolHitTest(px, py, &idx);
  if (pid == SOL_PID_WASTE)
    ok = SolTryAutoFound(&g_sol_waste);
  else if (pid >= SOL_PID_TAB0 && pid <= SOL_PID_TAB0 + 6)
  {
    col = pid - SOL_PID_TAB0;
    ok = SolTryAutoFound(&g_sol_tab[col]);
  }
  if (ok)
  {
    if (SolCheckWin())
      SolStartWin;
    else if (SolCanAutoComplete())
      g_sol_autocomplete = TRUE;
  }
}

U0 SolMouseDown(I64 px, I64 py)
{
  I64 pid, idx;
  if (g_sol_won || g_sol_autocomplete) return;
  pid = SolHitTest(px, py, &idx);
  if (pid == SOL_PID_STOCK)
    SolDeckClick;
  else
    SolBeginDrag(pid, idx, px, py);
}


U0 SolDrawIt(CTask *task, CDC *dc)
{
  I64 i, bx, by;

  if (g_sol_won && g_sol_canvas)
  {
    GrBlot(dc, 0, 0, g_sol_canvas);
    dc->color = DKGRAY;
    GrRect(dc, 190, 6, 260, 24);
    dc->color = YELLOW;
    GrPrint(dc, 206, 14, "*** YOU WIN! ***  N:new  ESC:quit");
    return;
  }

  SolDrawBoard(dc);

  if (g_sol_drag)
  {
    bx = g_sol_mx - g_sol_grab_dx;
    by = g_sol_my - g_sol_grab_dy;
    for (i = 0; i < g_sol_drag_n; i++)
      DrawCard(dc, bx, by + i * SOL_FU_VSTEP, &g_sol_drag_cards[i]);
  }

  if (g_sol_autocomplete)
  {
    dc->color = DKGRAY;
    GrRect(dc, 145, 192, 350, 24);
    dc->color = LTGREEN;
    GrPrint(dc, 170, 200, "Auto-completing...  Moves: %d", g_sol_moves);
  }

  dc->color = BLACK;
  GrRect(dc, 0, task->pix_height - 12, GR_WIDTH, 12);
  dc->color = WHITE;
  GrPrint(dc, 4, task->pix_height - 10,
    "Drag:move  Dbl/RClick:to foundation  Deck:deal  A:auto  N:new  ESC:quit");
}


U0 Solitaire()
{
  I64 arg1, arg2, msg;

  ZeroClass(&g_sol_stock);
  ZeroClass(&g_sol_waste);
  ArrayZero(g_sol_found, 4);
  ArrayZero(g_sol_tab, 7);
  ArrayZero(g_sol_drag_cards, 52);
  ArrayZero(g_sol_fly, SOL_MAX_FLY);

  card_w = SOL_CARD_W;
  card_h = SOL_CARD_H;
  SolNewGame;

  SettingsPush;
  Fs->text_attr = BLACK << 4 + WHITE;
  WinBorder;
  WinMax;
  DocCursor;
  DocClear;
  AutoComplete;
  Type("Solitaire.DD");
  "\n$FG,14$Press any key to start...$FG$\n";
  GetKey;
  DocClear;

  Fs->win_inhibit |= WIF_SELF_MS_L | WIF_SELF_MS_R;
  Fs->draw_it = &SolDrawIt;

  try
  {
    while (TRUE)
    {
      msg = ScanMsg(&arg1, &arg2,
              (1 << MSG_KEY_DOWN) | (1 << MSG_MS_MOVE) |
              (1 << MSG_MS_L_DOWN) | (1 << MSG_MS_L_UP) |
              (1 << MSG_MS_L_D_DOWN) | (1 << MSG_MS_R_DOWN));

      if (msg == MSG_KEY_DOWN)
      {
        if (arg1 == CH_ESC || arg1 == CH_SHIFT_ESC)
          goto sol_done;
        if (arg1 == 'n' || arg1 == 'N')
          SolNewGame;
        if ((arg1 == 'a' || arg1 == 'A') && !g_sol_won && SolCanAutoComplete())
          g_sol_autocomplete = TRUE;
      }
      else if (msg == MSG_MS_MOVE)
      {
        g_sol_mx = arg1;
        g_sol_my = arg2;
      }
      else if (msg == MSG_MS_L_DOWN)
      {
        g_sol_mx = arg1;
        g_sol_my = arg2;
        SolMouseDown(arg1, arg2);
      }
      else if (msg == MSG_MS_L_UP)
      {
        g_sol_mx = arg1;
        g_sol_my = arg2;
        SolEndDrag(arg1, arg2);
      }
      else if (msg == MSG_MS_L_D_DOWN && !g_sol_won && !g_sol_autocomplete)
        SolAutoFoundAt(arg1, arg2);
      else if (msg == MSG_MS_R_DOWN && !g_sol_won && !g_sol_autocomplete)
        SolAutoFoundAt(arg1, arg2);

      if (g_sol_won)
      {
        if (g_sol_anim) SolWinStep;
        Sleep(12);
      }
      else if (g_sol_autocomplete)
      {
        if (!SolAutoCompleteStep)
          g_sol_autocomplete = FALSE;
        if (SolCheckWin())
          SolStartWin;
        Sleep(40);
      }
      else
        Sleep(16);
    }
sol_done:
    ;
  }
  catch
    PutExcept;

  Fs->draw_it = NULL;
  Refresh;
  if (g_sol_canvas)
  {
    DCDel(g_sol_canvas);
    g_sol_canvas = NULL;
  }
  SettingsPop;
  DocClear;
}
