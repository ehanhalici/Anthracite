/* Preloaded into every generated C file through _ATS_CCOMP_PRELUDE_USER_ (set in
   CMakeLists.txt). patsopt emits that hook after all prelude/CATS includes and
   before any user code, so the prelude keeps its own unchecked definitions and
   every later use of an int/lint/llint operation resolves to the checked
   version in airlock.cats. g1int names are macros over the g0 names and are
   rescanned, so they are covered too. */
#ifndef ANTHRACITE_CHECKED_INT_CATS
#define ANTHRACITE_CHECKED_INT_CATS

#include "airlock.cats"

#undef atspre_g0int_add_int
#define atspre_g0int_add_int anth_checked_add_int
#undef atspre_g0int_sub_int
#define atspre_g0int_sub_int anth_checked_sub_int
#undef atspre_g0int_mul_int
#define atspre_g0int_mul_int anth_checked_mul_int
#undef atspre_g0int_div_int
#define atspre_g0int_div_int anth_checked_div_int
#undef atspre_g0int_mod_int
#define atspre_g0int_mod_int anth_checked_mod_int
#undef atspre_g0int_nmod_int
#define atspre_g0int_nmod_int anth_checked_mod_int
#undef atspre_g0int_neg_int
#define atspre_g0int_neg_int anth_checked_neg_int
#undef atspre_g0int_abs_int
#define atspre_g0int_abs_int anth_checked_abs_int
#undef atspre_g0int_succ_int
#define atspre_g0int_succ_int anth_checked_succ_int
#undef atspre_g0int_pred_int
#define atspre_g0int_pred_int anth_checked_pred_int
#undef atspre_g0int_add_lint
#define atspre_g0int_add_lint anth_checked_add_lint
#undef atspre_g0int_sub_lint
#define atspre_g0int_sub_lint anth_checked_sub_lint
#undef atspre_g0int_mul_lint
#define atspre_g0int_mul_lint anth_checked_mul_lint
#undef atspre_g0int_div_lint
#define atspre_g0int_div_lint anth_checked_div_lint
#undef atspre_g0int_mod_lint
#define atspre_g0int_mod_lint anth_checked_mod_lint
#undef atspre_g0int_nmod_lint
#define atspre_g0int_nmod_lint anth_checked_mod_lint
#undef atspre_g0int_neg_lint
#define atspre_g0int_neg_lint anth_checked_neg_lint
#undef atspre_g0int_abs_lint
#define atspre_g0int_abs_lint anth_checked_abs_lint
#undef atspre_g0int_succ_lint
#define atspre_g0int_succ_lint anth_checked_succ_lint
#undef atspre_g0int_pred_lint
#define atspre_g0int_pred_lint anth_checked_pred_lint
#undef atspre_g0int_add_llint
#define atspre_g0int_add_llint anth_checked_add_llint
#undef atspre_g0int_sub_llint
#define atspre_g0int_sub_llint anth_checked_sub_llint
#undef atspre_g0int_mul_llint
#define atspre_g0int_mul_llint anth_checked_mul_llint
#undef atspre_g0int_div_llint
#define atspre_g0int_div_llint anth_checked_div_llint
#undef atspre_g0int_mod_llint
#define atspre_g0int_mod_llint anth_checked_mod_llint
#undef atspre_g0int_nmod_llint
#define atspre_g0int_nmod_llint anth_checked_mod_llint
#undef atspre_g0int_neg_llint
#define atspre_g0int_neg_llint anth_checked_neg_llint
#undef atspre_g0int_abs_llint
#define atspre_g0int_abs_llint anth_checked_abs_llint
#undef atspre_g0int_succ_llint
#define atspre_g0int_succ_llint anth_checked_succ_llint
#undef atspre_g0int_pred_llint
#define atspre_g0int_pred_llint anth_checked_pred_llint

#endif
