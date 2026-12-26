/// The poses of every exercise, gym lift and stretch. One line each: `id view | props | pose > pose`.
///
/// Drawn on a grid where the floor is 0 and a standing person is 1.8 high. Facing right in `side`.
/// `+mat` is lying down, seen from above. `+loop` goes from the last pose straight to the first; the others go back
/// the way they came. A pose only names what changes since the one before it.
///
/// h hip · t torso (degrees from upright, + is forward) · n head · c round back · a/b near and far hand ·
/// l/r near and far ankle · f/g foot angle · capitals A/B: hand measured from the shoulder ·
/// E/D elbow and K/J knee, only when that limb points at you and looks shorter · s seconds to get there.
/// Setting a, l, f, A, E or K also sets the far side, unless that follows in the same pose.
///
/// Props: bench/box x x height · wall x · bar x y · rail x x y · held things: db, kb, ball, plate, trap, handle + joint ·
/// band and pole: from joint or point, to joint.
/// `scripts/draw_figures.py` draws them all in one picture, to check them without a Mac.
enum FigureLibrary {
    /// Read once, the first time a figure is shown.
    static let figures: [String: Figure] = Figure.read(source)

    static let source = """
    box-jump side+loop | box .35 1.05 .5 | h-.35,.92 t0 A.05,-.52 l-.35,.07 > h-.5,.6 t48 A-.45,-.2 s.6 > h.12,1.32 t12 A.35,.35 l.1,.68 f-30 s.35 > h.42,.98 t42 A.45,-.1 l.62,.57 f0 s.3 > h.62,1.42 t0 A.05,-.52 s.7
    lateral-bound front | | h-.42,.76 t-8 A.3,-.35 B-.2,-.42 l-.05,.38 r-.5,.07 > h0,1.02 t0 A.45,-.1 B-.45,-.1 l.35,.35 r-.35,.35 s.35 > h.42,.76 t8 A.2,-.42 B-.3,-.35 l.5,.07 r.05,.38 s.35
    med-ball-rotation front | wall .95, ball a | h-.08,.82 t-6 a-.5,.95 l.32,.07 r-.32,.07 > h.1,.86 t6 a.6,1.25 s.4
    med-ball-slam side | ball a | h0,.93 t-6 a.12,1.93 l0,.07 > h-.22,.6 t58 a.42,.24 s.4
    pogo-jumps side | | h0,.9 t3 A.16,-.42 l0,.07 > h0,1.1 l0,.27 f-50 s.25
    kb-swing side | kb a | h-.28,.76 t62 a-.02,.5 l0,.07 > h0,.93 t-3 a.5,1.3 s.6
    trap-bar-deadlift side | trap a | h-.27,.5 t48 a.1,.3 l.05,.07 > h.03,.93 t0 a.03,.89
    split-squat side | bench -1 -.5 .45, db a, db b | h.02,.88 t4 A0,-.54 l.2,.07 r-.62,.52 g200 > h-.08,.52 t10 A0,-.54
    goblet-squat side | db a | h0,.93 t0 A.2,-.08 l.05,.07 > h-.26,.4 t28 A.2,-.08
    single-leg-rdl side | db a, db b | h0,.92 t2 A0,-.54 l0,.07 r-.08,.12 > h-.1,.9 t78 A0,-.54 r-.93,1 g-80
    pull-up front | rail -.6 .6 2.35 | h0,1.3 t0 a.34,2.33 b-.34,2.33 l.07,.46 r-.07,.46 > h0,1.7 l.07,.86 r-.07,.86
    db-row side | bench -.85 .5 .45, db a | h-.35,.93 t76 b.2,.47 a.13,.52 l-.42,.07 r-.76,.52 g180 > a-.12,.86 t74
    landmine-press side | pole 1.1,.05 a | h0,.5 t4 a.24,1 l.4,.07 r-.42,.06 g180 > t8 a.42,1.42
    push-up side | | h-.02,.41 t69 n-6 a.46,.03 l-.85,.17 f-70 > h0,.21 t81
    inverted-row side | bar .34 1.06 | h-.15,.33 t70 a.34,1.05 l-.97,.09 f100 > h-.18,.53 t58
    nordic-curl side | bar -.5 .19 | h-.1,.5 t0 A.2,-.3 l-.52,.06 f180 > h.22,.36 t47 A.28,-.3 s1.8
    copenhagen front | bench -1.15 -.6 .45 | h-.12,.46 t76 E.41,.06 D-.02,.78 a.67,.05 b-.02,.52 r-.92,.53 l-.94,.34 > h-.12,.52 t80
    spanish-squat side | band .95,.47 k | h-.36,.52 t4 A.4,-.1 l.05,.07 > h-.37,.47
    calf-raise side | box -.12 .35 .15 | h0,1.06 t0 A.04,-.53 l0,.2 r-.14,.42 g-60 > h0,1.18 l0,.32 f-38 g-60 s1.2
    external-rotation front | | h0,.93 t0 E.46,1.4 D-.24,1.15 a.5,1.2 b-.25,.9 l.1,.07 r-.1,.07 > a.47,1.68 b-.25,.9
    ytw front+loop | db a, db b | h0,.93 t0 E.32,1.66 D-.32,1.66 a.42,1.9 b-.42,1.9 l.1,.07 r-.1,.07 > E.46,1.42 D-.46,1.42 a.72,1.42 b-.72,1.42 > E.43,1.32 D-.43,1.32 a.5,1.58 b-.5,1.58
    wrist-eccentric side | bench -.65 .05 .45, db a | h-.25,.54 t28 E.02,.68 a.27,.66 l.2,.07 > a.24,.55 s1.2
    single-leg-balance side+loop | | h0,.9 t6 A.3,-.3 l0,.07 r.55,.16 > h-.02,.86 r.2,.2 > h.02,.86 t22 r-.6,.18 > h0,.9 t6 r-.1,.2
    pallof-press front | band -1,1.25 a | h0,.9 t0 E.3,1.12 D-.3,1.12 a.04,1.2 b-.04,1.2 l.16,.07 r-.16,.07 > E.2,1.3 D-.2,1.3 a.04,1.28 b-.04,1.28
    dead-bug side+loop | | h.15,.12 t-90 a-.35,.66 l.57,.56 f90 > b-.87,.24 l1,.22 r.57,.56 > a-.35,.66 l.57,.56 > a-.87,.24 b-.35,.66 r1,.22
    side-plank front | | h-.1,.36 t74 E.43,.06 D-.02,.72 a.69,.05 b-.06,.47 l-.94,.07 r-.94,.15 > h-.1,.41 t77
    wall-sit side | wall -.33 | h-.2,.5 t0 A.32,-.38 l.24,.07 > h-.2,.48
    calf-hold side | | h0,.98 t0 A.04,-.53 l0,.14 f-28 > h0,1 l0,.16 f-33
    wrist-hold side | bench -.75 -.1 .45, box .1 .55 .72, db a | h-.4,.54 t8 E.12,.8 a.62,.8 l.02,.07 > t9
    shoulder-hold front | wall .62 | h0,.93 t0 E.27,1.15 D-.22,1.15 a.55,1.16 b-.24,.9 l.1,.07 r-.1,.07 > a.56,1.17 b-.24,.9
    adductor-squeeze side | ball k | h.1,.12 t-90 E-.14,.06 a.12,.05 l.5,.07 > l.48,.07
    forearm-rotation side | bench -.75 -.1 .45, box .1 .55 .72, kb a | h-.4,.54 t8 E.12,.8 a.5,.82 l.02,.07 > a.5,.9
    tib-raise side | wall -.2 | h-.06,.86 t0 A.04,-.53 l.24,.07 f0 > f38
    step-down side | box -.6 .16 .25 | h-.02,1.16 t4 A.3,-.3 l-.02,.32 r.24,.42 > h-.14,.98 t20 r.34,.12 s1.8
    scap-push-up side | | h-.045,.31 t78 E.43,.07 a.7,.05 l-.89,.17 f-70 > h-.045,.28 t82 c-.05
    farmer-carry side+loop | db a, db b | h0,.92 t2 A.02,-.54 l.26,.07 f12 r-.27,.13 g-30 s.45 > l0,.07 f0 r0,.2 g-20 s.45 > l-.27,.13 f-30 r.26,.07 g12 s.45 > l0,.2 f-20 r0,.07 g0 s.45
    incline-push-up side | bench .28 .85 .45 | h-.07,.63 t50 a.5,.47 l-.8,.17 f-70 > h0,.48 t54
    push-up-handles side | handle .46,.08 | h-.02,.44 t68 n-6 a.46,.1 l-.85,.17 f-70 > h0,.25 t80
    decline-push-up side | bench -1.15 -.6 .45 | h-.05,.54 t89 n-14 a.46,.03 l-.87,.55 f-80 > h-.05,.35 t101
    support-hold side | rail -.45 .45 .98 | h0,1.02 t0 a0,.99 l-.2,.32 f-60 > h0,1.04
    dip side | rail -.45 .45 .98 | h0,1.02 t3 a.02,.99 l-.2,.32 f-60 > h-.06,.76 t20 l-.42,.3
    band-pull-up front | rail -.6 .6 2.35, band 0,2.33 l | h0,1.3 t0 a.34,2.33 b-.34,2.33 l.03,.5 r-.09,.5 > h0,1.7 l.03,.9 r-.09,.9
    weighted-pull-up front | rail -.6 .6 2.35, plate l | h0,1.3 t0 a.34,2.33 b-.34,2.33 l.03,.46 r-.03,.46 > h0,1.7 l.03,.86 r-.03,.86
    reverse-lunge side | | h0,.93 t0 A0,-.53 l0,.07 > h-.28,.52 t5 A0,-.53 r-.74,.19 g-60
    box-pistol side | bench -.8 -.22 .42 | h0,.92 t4 A.4,-.2 l0,.07 r.18,.16 > h-.42,.52 t34 A.5,.05 r.48,.42 g20
    hip-thrust side | bench -1 -.45 .4, plate h | h-.18,.22 t-46 a-.1,.34 l.46,.07 > h-.02,.5 t-88 a.02,.62
    hamstring-walkout side | | h-.05,.3 t-66 E-.24,.06 a0,.05 l.34,.07 f25 > h-.02,.24 t-73 l.76,.07 f55 s1.5
    two-leg-calf-raise side | box -.12 .35 .15 | h0,1.06 t0 A.04,-.53 l0,.2 > h0,1.18 l0,.32 f-38 s1
    reverse-crunch side | | h.15,.12 t-90 E-.08,.06 a.16,.05 l.52,.56 f90 > h.1,.27 t-108 l.12,.9
    knee-raise side | bar 0 2.35 | h0,1.29 t0 a0,2.33 l0,.46 f-50 > h.04,1.31 t-10 l.36,1.2 f-20
    leg-raise side | bar 0 2.35 | h0,1.29 t0 a0,2.33 l0,.46 f-50 > h.02,1.31 t-12 l.86,1.56 f40
    hollow-hold side | | h0,.12 t-74 a-1,.42 l.84,.3 f60 > h0,.12 t-76 l.84,.26
    tuck-l-sit side | rail -.45 .45 .98 | h.04,1.03 t-4 a0,.99 l.36,.82 f0 > h.04,1.05 l.36,.88
    neck-side front | | h0,.14 t0 n0 K.5,.18 J-.5,.18 a.42,.26 b-.42,.26 l-.2,.08 r.2,.08 > n32
    chin-tuck side | bench -.6 .15 .45 | h-.2,.54 t0 n24 a.18,.6 l.24,.07 > n0 s.7
    doorway-chest front | post .5 | h-.02,.92 t0 E.46,1.38 D-.24,1.15 a.47,1.68 b-.25,.9 l.1,.07 r-.1,.07 > h-.14,.92 t-5 a.47,1.68 b-.38,.9
    cross-body front | | h0,.93 t0 E-.08,1.32 a-.36,1.34 D-.34,1.2 b-.08,1.24 l.1,.07 r-.1,.07 > E-.12,1.33 a-.4,1.35 D-.36,1.22 b-.12,1.26
    sleeper side+mat | | h0,.72 t0 E.29,1.2 a.29,1.47 D.2,1.42 b.3,1.44 K.4,.6 l.3,.2 > a.52,1.35 b.52,1.34
    thread-needle side | | h-.3,.5 t84 a.2,.03 l-.72,.06 f180 > h-.32,.5 t114 a-.22,.08 b.58,.04 n-20
    triceps-overhead front | | h0,.93 t0 E.24,1.7 a.04,1.5 D-.14,1.74 b.2,1.76 l.1,.07 r-.1,.07 > E.2,1.72 a0,1.46 D-.16,1.74 b.16,1.78 t-3
    wrist-flexor side | | h0,.93 t0 a.54,1.36 b.2,1.12 l0,.07 > b.48,1.3 a.54,1.36 b.5,1.33
    child-pose side | | h-.36,.34 t98 n10 K.04,.08 a.62,.05 l-.42,.06 f180 > h-.4,.31 t102 a.64,.05
    cat-cow side | | h-.3,.5 t84 n30 c.13 a.2,.03 l-.72,.06 f180 > n-30 c-.1 s1.6
    open-book side+mat | | h0,.72 t0 E.28,1.17 D.28,1.17 a.54,1.2 b.54,1.2 K.42,.68 l.36,.27 > E-.27,1.31 D.28,1.17 a-.52,1.25 b.54,1.2 s1.6
    hip-flexor side | | h-.02,.5 t2 A.12,-.42 l.42,.07 r-.46,.06 g180 > h.16,.44 t-4 A.12,-.42 s1.4
    pigeon side | | h-.08,.2 t12 K.34,.1 J-.5,.1 a.3,.05 l.06,.07 r-.92,.06 g180 > t62 a.72,.05 s1.6
    figure-four side | | h.15,.14 t-90 a.0,.4 J.1,.57 r.5,.66 g70 K.4,.42 l.08,.6 f110 > J.0,.55 r.4,.74 K.3,.46 l-.02,.6 a-.08,.4 s1.4
    frog front | | h0,.42 t0 K.5,.1 J-.5,.1 a.2,.05 b-.2,.05 E.3,.5 D-.3,.5 l.62,.1 r-.62,.1 > h0,.33 E.3,.4 D-.3,.4
    butterfly front | | h0,.14 t0 K.5,.24 J-.5,.24 a.08,.14 b-.08,.14 l.06,.08 r-.06,.08 > K.52,.13 J-.52,.13 s1.4
    knee-to-chest side | | h.12,.14 t-90 a.08,.52 l.32,.5 f40 > h.1,.17 t-96 a-.02,.52 l.22,.56 s1.4
    supine-twist front+mat | | h0,.8 t0 a.7,1.32 b-.7,1.32 K.12,.42 J-.06,.42 l.1,.1 r-.08,.1 > K.42,.68 J.36,.58 l.38,.28 r.3,.2 s1.6
    worlds-greatest side | | h-.12,.42 t58 b.3,.04 a.36,.1 l.36,.07 r-.92,.18 g-60 > a.32,1.22 b.3,.04 n-10 s1.3
    hamstring-standing side | box .42 .95 .3 | h0,.92 t4 a.2,.9 l.66,.38 f70 r0,.07 g0 > h-.06,.92 t52 a.5,.62 s1.4
    forward-fold side | | h0,.92 t12 A.04,-.52 l0,.07 > h-.12,.91 t146 c.06 n10 a.12,.12 s1.6
    quad-standing side | | h0,.92 t0 b.35,1.2 a-.2,.84 l-.18,.8 f110 r0,.07 g0 > h.04,.92 t-3 a-.22,.86 b.35,1.2 l-.2,.82 r0,.07 f110 g0
    calf-wall side | wall .6 | h-.08,.85 t14 a.57,1.3 l-.52,.07 r.24,.07 > h.0,.82 t18 s1.4
    adductor-side-lunge front | | h0,.86 t0 A.12,-.42 B-.12,-.42 l.52,.07 r-.52,.07 > h-.34,.56 t-6 A.1,-.36 B.1,-.36 s1.2
    ankle-rocks side | wall .62 | h-.04,.5 t2 a.53,1.05 l.4,.07 r-.46,.06 g180 > h.1,.47 t4 a.57,1.02 s1
    deep-squat side | | h-.24,.27 t26 A.26,-.16 l.05,.07 > h-.24,.25 t20
    leg-swings-front side | | h0,.92 t0 b.52,1.2 a-.2,1 l-.58,.35 f-50 r0,.07 g0 > l.68,.46 r0,.07 f30 g0 a.1,.95 b.52,1.2 s.7
    leg-swings-side front | | h0,.92 t0 A.35,-.35 B-.35,-.35 l.72,.42 r-.08,.07 > l-.34,.16 r-.08,.07 s.7
    arm-circles front+loop | | h0,.93 t0 E.24,1.7 D-.24,1.7 a.3,1.94 b-.3,1.94 l.1,.07 r-.1,.07 s.5 > E.45,1.43 D-.45,1.43 a.71,1.43 b-.71,1.43 s.5 > E.24,1.16 D-.24,1.16 a.3,.92 b-.3,.92 s.5 > E.2,1.4 D-.2,1.4 a.16,1.4 b-.16,1.4 s.5
    band-pull-apart front | band a b | h0,.93 t0 E.2,1.38 D-.2,1.38 a.2,1.34 b-.2,1.34 l.1,.07 r-.1,.07 > E.46,1.4 D-.46,1.4 a.72,1.4 b-.72,1.4 s.7
    torso-rotations front | | h0,.88 t0 a.62,1.15 b.12,1.12 l.28,.07 r-.28,.07 > a-.12,1.12 b-.62,1.15 s.8
    walking-lunge-twist side | | h0,.93 t0 a.45,1.25 l0,.07 > h-.2,.5 t4 l.26,.07 r-.68,.19 g-60 a.32,.9 > a.3,.95 b-.4,.95
    pogo-hops = pogo-jumps
    split-step front | | h0,.88 t0 A.2,-.35 B-.2,-.35 l.14,.07 r-.14,.07 > h0,1.05 l.2,.24 r-.2,.24 s.3 > h0,.7 l.44,.07 r-.44,.07 s.3
    approach-jumps side+loop | | h-.4,.9 t6 A.1,-.5 l-.22,.07 r-.62,.12 > h-.08,.66 t38 A-.45,-.25 l.05,.07 r-.12,.07 s.5 > h.1,1.18 t0 A.14,.52 l.06,.34 r-.02,.34 f-50 s.35 > h.12,.8 t18 A.3,-.3 l.12,.07 f0 s.35
    legs-up-wall side | wall .6 | h.42,.12 t-90 E.18,.06 a.42,.05 l.5,.97 f100 > l.48,.97
    box-breathing front | | h0,.14 t0 n0 K.5,.18 J-.5,.18 a.42,.26 b-.42,.26 l-.2,.08 r.2,.08 > h0,.155 a.42,.28 b-.42,.28 s4
    bench-press side | bench -.85 .16 .45, plate a | h.02,.54 t-90 a-.46,1.08 l.42,.07 > a-.4,.72
    incline-bench side | bench -.2 .28 .42, pole -.08,.4 -.5,.75, plate a | h.02,.53 t-50 a-.3,1.37 l.45,.07 > a-.2,1
    db-bench side | bench -.85 .16 .45, db a | h.02,.54 t-90 a-.46,1.08 l.42,.07 > a-.4,.7
    incline-db-bench side | bench -.2 .28 .42, pole -.08,.4 -.5,.75, db a | h.02,.53 t-50 a-.3,1.37 l.45,.07 > a-.2,.98
    chest-press side | bench -.25 .2 .42, pole -.17,.4 -.24,1.15, handle a | h0,.5 t-4 a.18,.92 l.42,.07 > a.48,.96
    cable-fly front | band a 1.1,1.9, band b -1.1,1.9 | h0,.93 t0 a.66,1.4 b-.66,1.4 l.1,.07 r-.1,.07 > a.05,1.02 b-.05,1.02
    pec-deck front | bench -.3 .3 .45, handle a, handle b | h0,.55 t0 E.46,1.04 D-.46,1.04 a.5,1.3 b-.5,1.3 K.2,.5 J-.2,.5 l.2,.07 r-.2,.07 > E.16,.98 D-.16,.98 a.12,1.24 b-.12,1.24
    deadlift side | plate a | h-.34,.6 t58 a.1,.34 l0,.07 > h0,.93 t0 a.08,.9
    barbell-row side | plate a | h-.28,.82 t62 a.14,.53 l0,.07 > a.02,.88
    cable-row side | bench -.35 .1 .36, box .7 .8 .5, band a 1.1,.75 | h-.12,.45 t10 a.45,.8 l.62,.3 f80 > t-6 a.06,.7
    t-bar-row side | pole -.9,.05 a, plate a | h-.28,.82 t62 a.14,.53 l0,.07 > a.06,.84
    lat-pulldown front | bench -.3 .3 .45, band a 0,2.3, band b 0,2.3, pole a b | h0,.55 t0 a.42,1.53 b-.42,1.53 K.2,.5 J-.2,.5 l.2,.07 r-.2,.07 > a.4,1.12 b-.4,1.12
    muscle-up front | rail -.6 .6 1.95 | h0,.92 t0 E.3,1.68 D-.3,1.68 a.28,1.93 b-.28,1.93 l.07,.3 r-.07,.3 > h0,1.4 E.41,1.74 D-.41,1.74 l.07,.62 r-.07,.62 > h0,1.94 E.3,2.18 D-.3,2.18 l.07,1.09 r-.07,1.09 s.7
    front-lever-row side | bar 0 1.92 | h.46,1.36 t-90 a0,1.9 l1.31,1.38 f80 > h.42,1.6 l1.27,1.62
    chin-up front | rail -.6 .6 2.35 | h0,1.3 t0 a.16,2.33 b-.16,2.33 l.07,.46 r-.07,.46 > h0,1.7 l.07,.86 r-.07,.86
    pullover side | bench -.85 .16 .45, db a | h.02,.54 t-90 a-.46,1.08 l.42,.07 > a-.97,.72 s1.2
    back-extension side | bench -.28 .14 .8 | h0,.92 t62 A.14,-.2 l-.75,.52 f-60 > t132 A.1,-.2 s1.2
    shrug front | db a, db b | h0,.9 t0 a.3,.86 b-.3,.86 l.1,.07 r-.1,.07 > h0,.93 a.3,.93 b-.3,.93 s.7
    pike-push-up side | | h-.15,.88 t133 a.42,.03 l-.55,.15 f-60 > h-.1,.76 t128
    handstand-push-up side | wall .3 | h0,1.13 t180 a.02,.06 l.12,1.97 f70 > h0,.87 l.12,1.71
    overhead-press side | plate a | h0,.93 t0 a.16,1.42 l0,.07 > a.03,1.96
    db-shoulder-press front | bench -.3 .3 .45, db a, db b | h0,.55 t0 a.44,1.24 b-.44,1.24 K.2,.5 J-.2,.5 l.2,.07 r-.2,.07 > a.26,1.58 b-.26,1.58
    shoulder-press-machine side | bench -.25 .2 .42, pole -.17,.4 -.24,1.15, handle a | h0,.5 t-4 a.2,1.1 l.42,.07 > a.06,1.52
    arnold-press front | bench -.3 .3 .45, db a, db b | h0,.55 t0 E.22,.84 D-.22,.84 a.18,1.1 b-.18,1.1 K.2,.5 J-.2,.5 l.2,.07 r-.2,.07 > E.44,.98 D-.44,.98 a.46,1.25 b-.46,1.25 > E.24,1.33 D-.24,1.33 a.26,1.58 b-.26,1.58
    lateral-raise front | db a, db b | h0,.93 t0 a.26,.9 b-.26,.9 l.1,.07 r-.1,.07 > a.71,1.42 b-.71,1.42
    front-raise side | db a | h0,.93 t0 a.08,.89 l0,.07 > a.54,1.42
    rear-delt-fly front | band a -1.1,1.6, band b 1.1,1.6 | h0,.93 t0 E.24,1.36 D-.24,1.36 a.05,1.4 b-.05,1.4 l.1,.07 r-.1,.07 > E.46,1.42 D-.46,1.42 a.72,1.42 b-.72,1.42
    face-pull side | band a 1.2,1.75 | h0,.93 t-3 E.24,1.44 a.5,1.5 l.08,.07 r-.12,.07 > E-.16,1.52 a.1,1.58
    upright-row front | pole a b | h0,.93 t0 E.22,1.15 D-.22,1.15 a.12,.9 b-.12,.9 l.1,.07 r-.1,.07 > E.44,1.52 D-.44,1.52 a.14,1.36 b-.14,1.36
    biceps-curl front | db a, db b | h0,.93 t0 E.22,1.15 D-.22,1.15 a.25,.89 b-.25,.89 l.1,.07 r-.1,.07 > a.27,1.38 b-.27,1.38
    barbell-curl side | plate a | h0,.93 t0 E0,1.14 a.08,.88 l0,.07 > E.03,1.15 a.2,1.36
    hammer-curl side | db a | h0,.93 t0 E0,1.14 a.06,.88 l0,.07 > E.03,1.15 a.2,1.36
    preacher-curl side | bench -.5 -.04 .42, box .04 .3 .78, plate a | h-.25,.52 t12 E.1,.86 a.35,.8 l.2,.07 > a.17,1.12
    cable-curl side | band a .5,.05 | h0,.93 t0 E0,1.14 a.12,.9 l0,.07 > E.03,1.15 a.2,1.36
    triceps-pushdown side | band a .3,2.2 | h0,.93 t6 E.05,1.14 a.27,1.29 l0,.07 > a.13,.88
    skull-crusher side | bench -.85 .16 .45, plate a | h.02,.54 t-90 E-.52,.83 a-.5,1.1 l.42,.07 > a-.75,.7
    overhead-triceps front | db a | h0,.93 t0 E.24,1.71 D-.24,1.71 a.04,1.54 b-.04,1.54 l.1,.07 r-.1,.07 > a.05,1.93 b-.05,1.93
    close-grip-bench = bench-press
    wrist-curl = wrist-eccentric
    reverse-wrist-curl = wrist-eccentric
    reverse-curl = barbell-curl
    squat side | plate a | h0,.93 t4 A-.06,.02 E0,1.17 l.03,.07 > h-.28,.44 t36 A-.06,.02 E.02,.58
    front-squat side | plate a | h0,.93 t0 A.12,.02 l.03,.07 > h-.24,.42 t18 A.12,.02
    pistol-squat side | | h0,.92 t4 A.4,-.2 l0,.07 r.2,.16 > h-.2,.31 t36 A.46,.1 r.62,.26 g30
    hack-squat side | pole -.68,1.62 -.05,.1 | h-.2,.86 t-22 A.12,-.46 l.15,.07 > h-.03,.45 A.12,-.42
    smith-squat = squat
    leg-press side | bench -.3 .15 .35, pole -.1,.32 -.48,.72, plate l | h0,.46 t-45 a.08,.38 l.36,.78 f135 > l.59,1.06
    lunge side | db a, db b | h0,.93 t0 A0,-.53 l0,.07 > h.24,.52 t4 A0,-.53 l.55,.07 r-.36,.19 g-60
    step-up side | box .12 .6 .4, db a, db b | h0,.88 t14 A0,-.53 l.32,.47 r-.12,.07 > h.3,1.33 t2 A0,-.53 l.32,.47 r.24,.47
    leg-extension side | bench -.35 .25 .48, pole -.24,.45 -.3,1.2, plate l | h-.08,.57 t-4 a-.02,.5 K.35,.56 l.32,.16 > l.75,.65 f60
    leg-curl side | bench -.45 .62 .45, plate l | h0,.55 t90 a.66,.2 K-.43,.52 l-.85,.5 f-80 > l-.5,.93 f-170
    romanian-deadlift side | plate a | h0,.93 t0 a.08,.9 l0,.07 > h-.22,.87 t72 a.12,.5
    sumo-deadlift front | pole a b | h0,.44 t0 a.14,.4 b-.14,.4 l.44,.07 r-.44,.07 > h0,.84 a.14,.8 b-.14,.8
    hip-abduction front | bench -.3 .3 .45 | h0,.55 t0 a.3,.58 b-.3,.58 K.12,.5 J-.12,.5 l.12,.07 r-.12,.07 > K.4,.5 J-.4,.5 l.4,.07 r-.4,.07
    hip-adduction front | bench -.3 .3 .45 | h0,.55 t0 a.3,.58 b-.3,.58 K.4,.5 J-.4,.5 l.4,.07 r-.4,.07 > K.12,.5 J-.12,.5 l.12,.07 r-.12,.07
    standing-calf-raise = two-leg-calf-raise
    seated-calf-raise side | bench -.45 .02 .45, plate k | h-.22,.54 t2 a.08,.68 l.22,.07 > l.22,.16 f-35 a.08,.74
    cable-crunch side | band a .4,2.2 | h-.15,.5 t16 a.14,1.18 l-.52,.06 f180 > h-.2,.48 t76 c.08 a.42,.72
    hanging-leg-raise = leg-raise
    ab-wheel side | plate a | h-.12,.5 t56 a.42,.16 l-.55,.06 f180 > h.18,.34 t84 a1.08,.16 s1.4
    weighted-sit-up side | plate a | h.1,.12 t-88 a-.26,.32 l.6,.07 > t-14 a.2,.6
    wood-chop front | band a 1.1,2.1 | h.05,.9 t6 E.52,1.46 D.2,1.53 a.55,1.72 b.42,1.66 l.24,.07 r-.24,.07 > h-.06,.82 t-8 E-.06,1.08 D-.5,1.1 a-.2,.84 b-.3,.9
    russian-twist front | plate a | h0,.14 t0 a.36,.4 b.26,.44 K.22,.44 J-.22,.44 l.12,.16 r-.12,.16 > a-.26,.44 b-.36,.4
    """
}
