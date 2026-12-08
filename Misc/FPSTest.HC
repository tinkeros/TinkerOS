// This FPS test shows how Seth Cores can help draw faster
// when Adam Core 0 is saturated with work.
//
// This really only helps on older systems with high resolutions.
//
// You can run TinkerOS on QEMU w/o KVM acceleration to simulate
// an older system and if you set a high resolution like 1920x1200
// then you'll notice this helps.

I64 ts_i;
F64 ts_t0;


#define SQUARE_GAP   5
#define SQUARE_SIZE 20

U0 DrawSqr(CDC* dc, I64 x, I64 y, U8 color)
{
  I64 i,j;
  for (i = 0; i < SQUARE_SIZE; i++)
    for (j = 0; j < SQUARE_SIZE; j++)
     if (0<=x + i<dc->width && 0<=y + j<dc->height)
       dc->body[x + i + (y + j)* dc->width_internal] = color;
}

U0 DoTest()
{
  I64 x, y;
  F64 t_start=tS;
  CDC *dc=DCAlias;

  FPSProf;
  while (tS-t_start<5)
  {
    x = FloorI64(RandU16 % dc->width, SQUARE_SIZE + SQUARE_GAP);
    y = FloorI64(RandU16 % (dc->height-8), SQUARE_SIZE + SQUARE_GAP)+8;
    DrawSqr(dc, x, y, RandRange(0,238));
    Yield;
  }


  DCFill(dc);
  DCDel(dc);
}

U0 TS(U8 *desc, I64 i)
{
  U8 *st=MStrPrint("%d. %s - %d Seth GFX helpers",ts_i,desc,i);
  if (*desc)
    progress3_max=1;
  else
    progress3_max=0;
  StrPrint(progress3_desc,"%*hc%s",
      (PROGRESS_DESC_LEN-StrLen(st))>>1,CH_SPACE,st);
  Free(st);
  progress4=ts_i++;
  progress4_max=MinI64(mp_cnt,9);
  progress4_t0=ts_t0;
  *progress4_desc=0;
}


U0 FPSTest(I64 targetFPS=120)
{
  I64 i, single_max=0, old_fps_target;
  F64 *single_thread_game, single_max_fps=0;
  old_fps_target=fps_master;
  "Current FPS target: %d\n",old_fps_target;
  "Setting target FPS to %d for benchmark...\n"
  ,targetFPS;
  SetFPS(targetFPS);
  single_thread_game=CAlloc(sizeof(F64)*mp_cnt);
  ts_t0=tS;
  ts_i=0;
  FPSProfReset;
  for (i=0; i<MinI64(mp_cnt,9); i++)
  {
    SetGrSethHelperCnt(i);
    TS("RandSqrt",i);
    DoTest;
    single_thread_game[i]=FPSProf;
    if (single_thread_game[i]>single_max_fps)
    {
      single_max_fps=single_thread_game[i];
      single_max=i;
    }
  }
  "Elapsed Time:%5.3f\n"
  ,tS-ts_t0;
  "Target FPS was: %d\n"
  ,targetFPS;
  "Test results:\n";
  for (i=0; i<MinI64(mp_cnt,9); i++)
  {
    "Helpers: %d Saturated Adam test FPS: %1.2f\n",
      i,single_thread_game[i];
  }
  "Best test FPS %1.2f with (%d Seth GFX helpers)\n",
    single_thread_game[single_max],single_max;
  SetFPS(old_fps_target);
}

Bool mute=Mute(1);
ProgressBarsRst;
ms.show=0;
SetScreenSaverTimeout(0);
FPSTest;
ms.show=1;
progress4_max=0;
FPSProfReset;
ProgressBarsRst;
Mute(mute);
