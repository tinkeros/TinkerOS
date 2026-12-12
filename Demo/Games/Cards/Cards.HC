
I64 card_w = 45, card_h = 63;
#define CARD_W          card_w
#define CARD_H          card_h
#define CARD_TS         (MaxI64(1, CARD_W / 45))
#define CARD_IDX_H      (2 + 16 * CARD_TS)

#define SUIT_CLUBS       0
#define SUIT_DIAMONDS    1
#define SUIT_HEARTS      2
#define SUIT_SPADES      3

#define RANK_ACE         1
#define RANK_JACK       11
#define RANK_QUEEN      12
#define RANK_KING       13

#define MAX_DECKS        6
#define CARDS_PER_DECK  52
#define MAX_SHOE_SIZE   (MAX_DECKS * CARDS_PER_DECK)

class CCard
{
  U8 rank;
  U8 suit;
};

class CDeck
{
  CCard cards[MAX_SHOE_SIZE];
  I64   count;
  I64   top;
};

U8 cards_rank_buf[4] = {0, 0, 0, 0};

U8 *cards_rank_names[14] = {"","Ace","Two","Three","Four","Five","Six","Seven",
                             "Eight","Nine","Ten","Jack","Queen","King"};
U8 *cards_suit_names[4]  = {"Clubs","Diamonds","Hearts","Spades"};

CDC *cards_back_image = NULL;
U0 (*cards_back_fn)(CDC *dc, I64 x, I64 y, I64 w, I64 h) = NULL;

U0 CardBackClear()
{
  if (cards_back_image)
  {
    DCDel(cards_back_image);
    cards_back_image = NULL;
  }
  cards_back_fn = NULL;
}

U0 CardBackSetGR(U8 *filename)
{
  CDC *src, *tmp;
  I64  iw, ih;
  if (cards_back_image)
  {
    DCDel(cards_back_image);
    cards_back_image = NULL;
  }
  if (!filename) return;
  src = GRRead(filename);
  if (!src) return;
  iw = CARD_W - 2;
  ih = CARD_H - 2;
  tmp = DCNew(iw, ih);
  tmp->color = LTBLUE;
  GrRect(tmp, 0, 0, iw, ih);
  GrBlot(tmp, 0, 0, src);
  DCDel(src);
  cards_back_image = tmp;
}

U0 CardBackSetFn(U8 *fn)
{
  cards_back_fn = fn;
}

Bool CardIsRed(CCard *c)
{
  return (c->suit == SUIT_HEARTS || c->suit == SUIT_DIAMONDS);
}

U8 *CardRankStr(U8 rank)
{
  switch (rank)
  {
  case RANK_ACE:   return "A";
  case RANK_JACK:  return "J";
  case RANK_QUEEN: return "Q";
  case RANK_KING:  return "K";
  case 10:         return "10";
  }
  cards_rank_buf[0] = '0' + rank;
  cards_rank_buf[1] = 0;
  return cards_rank_buf;
}

U8 *CardSuitStr(U8 suit)
{
  switch (suit)
  {
  case SUIT_CLUBS:    return "C";
  case SUIT_DIAMONDS: return "D";
  case SUIT_HEARTS:   return "H";
  case SUIT_SPADES:   return "S";
  }
  return "?";
}

U8 *CardName(CCard *c, U8 *buf)
{
  StrPrint(buf, "%s of %s", cards_rank_names[c->rank], cards_suit_names[c->suit]);
  return buf;
}

U0 DeckInit(CDeck *d, I64 num_decks = 1)
{
  I64 i, s, r, idx;
  if (num_decks < 1) num_decks = 1;
  if (num_decks > MAX_DECKS) num_decks = MAX_DECKS;
  idx = 0;
  for (i = 0; i < num_decks; i++)
    for (s = 0; s < 4; s++)
      for (r = 1; r <= 13; r++)
      {
        d->cards[idx].rank = r;
        d->cards[idx].suit = s;
        idx++;
      }
  d->count = idx;
  d->top   = 0;
}

U0 DeckShuffle(CDeck *d)
{
  I64   i, j;
  CCard tmp;
  for (i = d->count - 1; i > d->top; i--)
  {
    j            = d->top + RandU16 % (i - d->top + 1);
    ClassCpy(&tmp, &d->cards[i]);
    ClassCpy(&d->cards[i], &d->cards[j]);
    ClassCpy(&d->cards[j], &tmp);
  }
}

U0 DeckReset(CDeck *d)
{
  d->top = 0;
}

I64 DeckCardsLeft(CDeck *d)
{
  return d->count - d->top;
}

Bool DeckDeal(CDeck *d, CCard *out)
{
  if (d->top >= d->count) return FALSE;
  ClassCpy(out, &d->cards[d->top]);
  d->top++;
  return TRUE;
}

I64 CardValue(CCard *c)
{
  if (c->rank == RANK_ACE)   return 11;
  if (c->rank >= 10)         return 10;
  return c->rank;
}

I64 HandValue(CCard *hand, I64 n)
{
  I64 i, total, aces;
  total = 0;
  aces  = 0;
  for (i = 0; i < n; i++)
  {
    if (hand[i].rank == RANK_ACE)
    {
      total += 11;
      aces++;
    }
    else if (hand[i].rank >= 10)
      total += 10;
    else
      total += hand[i].rank;
  }
  while (total > 21 && aces > 0)
  {
    total -= 10;
    aces--;
  }
  return total;
}

#define CARDS_GLYPH_MAX  16
#define CARDS_GLYPH_DIM  (2*CARDS_GLYPH_MAX+1)

U8   cards_glyph_mask[4][CARDS_GLYPH_MAX+1][CARDS_GLYPH_DIM*CARDS_GLYPH_DIM];
Bool cards_glyph_ready[4][CARDS_GLYPH_MAX+1];
MemSet(cards_glyph_mask, 0, sizeof(cards_glyph_mask));
MemSet(cards_glyph_ready, 0, sizeof(cards_glyph_ready));

Bool CardsInCircle(F64 u, F64 v, F64 cu, F64 cv, F64 r)
{
  return Sqr(u-cu)+Sqr(v-cv) <= r*r;
}

Bool CardsInStem(F64 u, F64 v)
{
  return v >= 0.2 && v <= 1.0 && Abs(u) <= 0.08+0.40*(v-0.2)/0.8;
}

Bool CardsSuitInside(I64 suit, F64 u, F64 v)
{
  switch (suit)
  {
  case SUIT_DIAMONDS:
    return Abs(u)/0.85+Abs(v) <= 1.0;
  case SUIT_HEARTS:
    if (CardsInCircle(u,v,-0.47,-0.45,0.50) ||
        CardsInCircle(u,v, 0.47,-0.45,0.50))
      return TRUE;
    return v >= -0.45 && Abs(u) <= 0.97*(1.0-v)/1.45;
  case SUIT_SPADES:
    if (CardsInCircle(u,v,-0.45,0.12,0.45) ||
        CardsInCircle(u,v, 0.45,0.12,0.45))
      return TRUE;
    if (v >= -1.0 && v <= 0.12 && Abs(u) <= 0.90*(v+1.0)/1.12)
      return TRUE;
    return CardsInStem(u,v);
  case SUIT_CLUBS:
    if (CardsInCircle(u,v, 0.00,-0.56,0.36) ||
        CardsInCircle(u,v,-0.55, 0.12,0.36) ||
        CardsInCircle(u,v, 0.55, 0.12,0.36) ||
        CardsInCircle(u,v, 0.00, 0.00,0.17))
      return TRUE;
    return CardsInStem(u,v);
  }
  return FALSE;
}

U8 *cards_small_club[5] = {NULL, NULL, NULL,
  "..###.."
  "..###.."
  "##.#.##"
  "#######"
  "##.#.##"
  "...#..."
  "..###..",
  "...###..."
  "..#####.."
  "...###..."
  "##.###.##"
  "#########"
  "##..#..##"
  "....#...."
  "...###..."
  "..#####.."};
U8 *cards_small_spade[5] = {NULL, NULL, NULL,
  "...#..."
  "..###.."
  ".#####."
  "#######"
  "#######"
  "...#..."
  "..###..",
  "....#...."
  "...###..."
  "..#####.."
  ".#######."
  "#########"
  "#########"
  ".##.#.##."
  "....#...."
  "..#####.."};
U8 *cards_small_diamond[5] = {NULL, NULL, NULL,
  "...#..."
  "..###.."
  ".#####."
  "#######"
  ".#####."
  "..###.."
  "...#...",
  "....#...."
  "...###..."
  "..#####.."
  ".#######."
  "#########"
  ".#######."
  "..#####.."
  "...###..."
  "....#...."};

U8 *CardsGlyphMask(I64 suit, I64 sz)
{
  I64 i, j, si, sj, hits, d = 2*sz+1;
  F64 u, v;
  U8 *m = cards_glyph_mask[suit][sz], *pic = NULL;
  if (!cards_glyph_ready[suit][sz])
  {
    if (sz == 3 || sz == 4)
    {
      if (suit == SUIT_CLUBS)    pic = cards_small_club[sz];
      if (suit == SUIT_SPADES)   pic = cards_small_spade[sz];
      if (suit == SUIT_DIAMONDS) pic = cards_small_diamond[sz];
    }
    if (pic)
    {
      for (i = 0; i < d*d; i++)
        m[i] = pic[i] == '#';
      cards_glyph_ready[suit][sz] = TRUE;
      return m;
    }
    for (j = -sz; j <= sz; j++)
      for (i = -sz; i <= sz; i++)
      {
        hits = 0;
        for (sj = -1; sj <= 1; sj++)
          for (si = -1; si <= 1; si++)
          {
            u = (i + si/3.0) / (sz + 0.5);
            v = (j + sj/3.0) / (sz + 0.5);
            if (CardsSuitInside(suit, u, v))
              hits++;
          }
        m[(j+sz)*d + i+sz] = hits >= 5;
      }
    cards_glyph_ready[suit][sz] = TRUE;
  }
  return m;
}

U0 DrawSuitGlyph(CDC *dc, I64 cx, I64 cy, U8 suit, I64 sz, Bool flip=FALSE)
{
  I64 i, j, row, start, d;
  U8 *m;
  if (suit > SUIT_SPADES) return;
  if (sz < 1) sz = 1;
  if (sz > CARDS_GLYPH_MAX) sz = CARDS_GLYPH_MAX;
  m = CardsGlyphMask(suit, sz);
  d = 2*sz+1;
  for (j = 0; j < d; j++)
  {
    if (flip) row = d-1-j; else row = j;
    i = 0;
    while (i < d)
    {
      if (m[row*d + i])
      {
        start = i;
        while (i < d && m[row*d + i])
          i++;
        GrHLine(dc, cx-sz+start, cx-sz+i-1, cy-sz+j);
      }
      else
        i++;
    }
  }
}

U0 DrawSuitSymbolColored(CDC *dc, I64 cx, I64 cy, U8 suit, I64 sz,
                         Bool flip=FALSE)
{
  if (suit == SUIT_HEARTS || suit == SUIT_DIAMONDS)
    dc->color = RED;
  else
    dc->color = BLACK;
  DrawSuitGlyph(dc, cx, cy, suit, sz, flip);
}

U0 DrawSuitSymbol(CDC *dc, I64 cx, I64 cy, U8 suit, I64 sz)
{
  DrawSuitSymbolColored(dc, cx, cy, suit, sz);
}

U8 *cards_pip_layout[11] = {"","","CaCm","CaCgCm","LaRaLmRm",
  "LaRaCgLmRm","LaRaLgRgLmRm","LaRaCdLgRgLmRm","LaRaCdLgRgCjLmRm",
  "LaRaLeReCgLiRiLmRm","LaRaCcLeReLiRiCkLmRm"};

#define CARDS_PIP_TOP     (3 + 16 * CARD_TS)
#define CARDS_PIP_BOT     (CARD_H - CARDS_PIP_TOP)
#define CARDS_PIP_SZ      (CARD_W/15)
#define CARDS_CORNER_SZ   (3 * CARD_TS)

U0 CardsText(CDC *dc, I64 x, I64 y, U8 *s, I64 sc)
{
  I64 ch, row, col;
  U64 bits;
  if (sc <= 1)
  {
    GrPrint(dc, x, y, "%s", s);
    return;
  }
  while (ch = *s++)
  {
    bits = text.font[ch];
    for (row = 0; row < FONT_HEIGHT; row++)
      for (col = 0; col < FONT_WIDTH; col++)
        if (Bt(&bits, row * FONT_WIDTH + col))
          GrRect(dc, x + col * sc, y + row * sc, sc, sc);
    x += FONT_WIDTH * sc;
  }
}

U0 DrawCardFrame(CDC *dc, I64 x, I64 y)
{
  dc->color = WHITE;
  GrRect(dc, x+1, y+1, CARD_W-2, CARD_H-2);
  dc->color = DKGRAY;
  GrHLine(dc, x+1,          x+CARD_W-2, y);
  GrHLine(dc, x+1,          x+CARD_W-2, y+CARD_H-1);
  GrVLine(dc, x,            y+1,        y+CARD_H-2);
  GrVLine(dc, x+CARD_W-1,   y+1,        y+CARD_H-2);
}

U0 DrawCard(CDC *dc, I64 x, I64 y, CCard *c)
{
  U8  *rs, *lay;
  I64  col, rw, cx, cy, px, py, row, ts, ins;

  if (CardIsRed(c)) col = RED; else col = BLACK;
  rs = CardRankStr(c->rank);
  rw = StrLen(rs);
  cx = x + CARD_W/2;
  cy = y + CARD_H/2;

  DrawCardFrame(dc, x, y);

  ts = CARD_TS;

  dc->color = col;
  CardsText(dc, x+2, y+2, rs, ts);
  DrawSuitSymbolColored(dc, x+2+4*ts, y+2+13*ts, c->suit, CARDS_CORNER_SZ);
  dc->color = col;
  CardsText(dc, x+CARD_W-2-rw*FONT_WIDTH*ts, y+CARD_H-2-FONT_HEIGHT*ts, rs, ts);
  DrawSuitSymbolColored(dc, x+CARD_W-3-4*ts, y+CARD_H-3-13*ts, c->suit,
                        CARDS_CORNER_SZ);

  if (c->rank == RANK_ACE)
  {
    DrawSuitSymbolColored(dc, cx, cy, c->suit, CARD_W*10/45);
  }
  else if (c->rank >= RANK_JACK)
  {
    ins = 3 + 8*ts;
    dc->color = col;
    GrBorder(dc, x+ins, y+ins, x+CARD_W-1-ins, y+CARD_H-1-ins);
    dc->color = YELLOW;
    GrRect(dc, x+ins+1, y+ins+1, CARD_W-2*ins-2, CARD_H-2*ins-2);
    dc->color = col;
    CardsText(dc, cx-FONT_WIDTH*ts/2, y+ins+3, rs, ts);
    CardsText(dc, cx-FONT_WIDTH*ts/2, y+CARD_H-ins-3-FONT_HEIGHT*ts, rs, ts);
    DrawSuitSymbolColored(dc, cx, cy, c->suit, CARD_W*6/45);
  }
  else if (c->rank <= 10)
  {
    lay = cards_pip_layout[c->rank];
    while (*lay)
    {
      switch (lay[0])
      {
      case 'L': px = x+CARD_W/3; break;
      case 'R': px = x+CARD_W-1-CARD_W/3; break;
      default:  px = cx;
      }
      row = lay[1] - 'a';
      py = y + CARDS_PIP_TOP + (row*(CARDS_PIP_BOT-CARDS_PIP_TOP)+6)/12;
      DrawSuitSymbolColored(dc, px, py, c->suit, CARDS_PIP_SZ);
      lay += 2;
    }
  }
}

U0 DrawCardBack(CDC *dc, I64 x, I64 y)
{
  I64 i, iw, ih;
  U0 (*fn)(CDC *, I64, I64, I64, I64);

  iw = CARD_W - 2;
  ih = CARD_H - 2;

  DrawCardFrame(dc, x, y);

  if (cards_back_fn)
  {
    fn = cards_back_fn;
    fn(dc, x + 1, y + 1, iw, ih);
    return;
  }

  if (cards_back_image)
  {
    GrBlot(dc, x + 1, y + 1, cards_back_image);
    return;
  }

  dc->color = LTBLUE;
  GrRect(dc, x + 3, y + 3, CARD_W - 6, CARD_H - 6);
  dc->color = 1;
  for (i = x + 3; i < x + CARD_W - 3; i += 5)
    GrVLine(dc, i, y + 3, y + CARD_H - 4);
  for (i = y + 3; i < y + CARD_H - 3; i += 5)
    GrHLine(dc, x + 3, x + CARD_W - 4, i);
  dc->color = WHITE;
  GrHLine(dc, x + 3, x + CARD_W - 4, y + 3);
  GrHLine(dc, x + 3, x + CARD_W - 4, y + CARD_H - 4);
  GrVLine(dc, x + 3,          y + 3, y + CARD_H - 4);
  GrVLine(dc, x + CARD_W - 4, y + 3, y + CARD_H - 4);
}

U0 DrawCardSlot(CDC *dc, I64 x, I64 y)
{
  I64 i;
  dc->color = DKGRAY;
  for (i = x; i < x + CARD_W - 1; i += 4)
  {
    GrPlot(dc, i,     y);
    GrPlot(dc, i + 1, y);
    GrPlot(dc, i,     y + CARD_H - 1);
    GrPlot(dc, i + 1, y + CARD_H - 1);
  }
  for (i = y; i < y + CARD_H - 1; i += 4)
  {
    GrPlot(dc, x,              i);
    GrPlot(dc, x,              i + 1);
    GrPlot(dc, x + CARD_W - 1, i);
    GrPlot(dc, x + CARD_W - 1, i + 1);
  }
}

U0 DrawCardFan(CDC *dc, I64 x, I64 y, CCard *cards, I64 n,
               I64 step, Bool face_down = FALSE)
{
  I64 i;
  for (i = 0; i < n; i++)
    if (face_down)
      DrawCardBack(dc, x + i * step, y);
    else
      DrawCard(dc, x + i * step, y, &cards[i]);
}

U0 DrawCardPile(CDC *dc, I64 x, I64 y, CCard *cards, I64 n,
                I64 vstep, Bool face_down = FALSE)
{
  I64 i;
  for (i = 0; i < n; i++)
    if (face_down)
      DrawCardBack(dc, x, y + i * vstep);
    else
      DrawCard(dc, x, y + i * vstep, &cards[i]);
}
