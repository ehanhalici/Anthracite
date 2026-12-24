# cores.sh, for the scripts beside it: the only cores the verification runs on. ANTHRACITE_VERIFY_CORES lists them as
# taskset does (6-11,18-23), 0-11 when it says nothing. CPUS has them one by one, those of one physical core side by side,
# so that parts of the list next to each other share no physical core but the one at the seam.
export ANTHRACITE_VERIFY_CORES=${ANTHRACITE_VERIFY_CORES:-0-11}
cores_listed() (
  set -o pipefail
  [[ "$ANTHRACITE_VERIFY_CORES" =~ ^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$ ]] || return 1
  for part in ${ANTHRACITE_VERIFY_CORES//,/ }; do
    for n in $(seq "${part%-*}" "${part#*-}"); do
      [ -d "/sys/devices/system/cpu/cpu$n" ] || return 1
      echo "$(sed 's/[-,].*//' "/sys/devices/system/cpu/cpu$n/topology/thread_siblings_list") $n"
    done
  done | sort -n -k1,1 -k2,2 -u | cut -d' ' -f2
)
CPUS=($(cores_listed)) || { echo "CEKIRDEK LISTESI YANLIS: ANTHRACITE_VERIFY_CORES=$ANTHRACITE_VERIFY_CORES"; exit 2; }
# How many physical cores they are of.
PHYSICAL=$(for n in "${CPUS[@]}"; do cat "/sys/devices/system/cpu/cpu$n/topology/thread_siblings_list"; done | sort -u | wc -l)
export PYTHON_CPU_COUNT=${#CPUS[@]}   # as many processes as cores, for the gates that start one for each
# cores FROM COUNT : that part of them, as taskset takes it
cores() { local part=("${CPUS[@]:$1:$2}"); (IFS=,; echo "${part[*]}"); }
# apart COUNT : so many of them that are of different physical cores, as far as there are
apart() {
  local n core seen=" " part=()
  for n in "${CPUS[@]}"; do
    core=$(cat "/sys/devices/system/cpu/cpu$n/topology/thread_siblings_list")
    [[ "$seen" = *" $core "* ]] || { seen+="$core "; part+=("$n"); }
    [ ${#part[@]} -lt "$1" ] || break
  done
  (IFS=,; echo "${part[*]}")
}
