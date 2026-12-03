#!/bin/bash

# wrapper around SDCC to let the external interface look more gcc-alike
#
# Differences:
# - if a .cpp files is given as input temporarly copy it to .c and compile it
#   as a c file. This will break the dependency check, as it expects the
#   full original filename, but as this happens only for the original .ino
#   file it is not a big loss.
# - generate .rel files, but copy them as .o files as well to satisfy the
#   dependency checker on following builds


VERBOSE=0
USE_COLOR=0
if [ "$1" == "-v" ]; then
	VERBOSE=1;
	shift
elif [ "$1" == "-vv" ]; then
	VERBOSE=2
#	USE_COLOR=1
	set -x
	shift
fi


if [ $USE_COLOR -gt 0 ]; then
# ANSI color codes to beautify the output:
BLACK='\033[0;30m'
RED='\033[0;31m'
GREEN='\033[0;32m'
ORANGE='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
LGRAY='\033[0;37m'
DGRAY='\033[1;30m'
LRED='\033[1;31m'
LGREEN='\033[1;32m'
YELLOW='\033[1;33m'
LBLUE='\033[1;34m'
LPURPLE='\033[1;35m'
LCYAN='\033[1;36m'
WHITE='\033[1;37m'
OFF='\033[0m'
fi

# check if cp is in the path using 'command -v' (a builtin POSIX function)
if ! command -v cp > /dev/null; then
	# Ok, this means we are on a Windows system and we have to find a
	# way to access cp and rm in ../win. A simple 'cd ../win' or
	# '../win/cp' does't work, as the current working directory is still
	# the Arduino binary directory.
	#
	# This looks ok, but it doesn't work on some Windows systems:
	# (No idea why)
	# PATH="${0%/wrapper/*}"/win:$PATH
	#
	# This is technically wrong, but surprisingly it works with Windows:
	# cd $0/../..
	# PATH=$(pwd)/win:$PATH
	#
	# Use cd/pwd as a replacement for 'realpath' using only builtins.
	# It has the positive side effect of converting from Windows to Unix
	# path syntax avoiding all these backslash issues.
	cd "${0%/wrapper/*}"
	PATH=$(pwd)/win:$PATH
fi

# echo the full command line in cyan:
if [ $VERBOSE -gt 0 ]; then
	>&2 echo -ne "${CYAN}"
	>&2 echo -n  "${@}"
	>&2 echo -e  "${OFF}"
fi

# echo the mark id in green and the compiler call in white:
SDCC=$1
SRC=$2
OBJ=$3
REL=${OBJ%.o}.rel
MARK=$4
shift 4

if [ $VERBOSE -gt 0 ]; then
	>&2 echo -ne "${GREEN}Mark $MARK:${OFF}"
	>&2 echo "$SDCC" "$@" "$SRC" -o "$OBJ"
fi

# Preprocessor runs (library detection and prototype generation).
# Arduino CLI >=1.5 passes *.cpp.merged sources and gcc-style -MMD/-MF flags
# that SDCC does not support the same way.
#
# NOTE: on Windows this script is executed by busybox ash (see
# compiler.wrapper.path.windows in platform.txt), so this file has to stay
# POSIX sh compatible: no bash arrays ( FILTERED_ARGS=() / ${FILTERED_ARGS[@]} ).
if [ "$MARK" = "re12" ]; then
	ARGC_BEFORE=$#
	skip_next=0
	# "for" expands its word list exactly once, so rebuilding "$@" here is safe
	for arg in "$@"; do
		if [ $skip_next -eq 1 ]; then
			skip_next=0
			continue
		fi
		case "$arg" in
			-c|-MMD)
				# standalone switches: drop them without eating the next argument
				continue
				;;
			-MF)
				# -MF <file>: the following filename has to be dropped as well
				skip_next=1
				continue
				;;
		esac
		set -- "$@" "$arg"
	done
	# throw away the original arguments, keep only the filtered ones
	shift $ARGC_BEFORE

	case "$SRC" in
		*.cpp.merged)
			"$SDCC" "$@" -x c "$SRC" -o "$OBJ"
			exit $?
			;;
		*.cpp)
			"$SDCC" "$@" -x c --include dummy_variable_main.h "$SRC" -o "$OBJ"
			exit $?
			;;
		*.c)
			"$SDCC" "$@" "$SRC" -o "$OBJ"
			exit $?
			;;
	esac
	exit 1
fi

case "$SRC" in
	*.cpp.merged|*.cpp)
		# use -x c to compile as c, add a reference to main to pull in main.c
		# *.cpp.merged is used by Arduino CLI >=1.5 for library detection and prototypes
		"$SDCC" "$@" -x c --include dummy_variable_main.h "$SRC"  -o "$OBJ"
		ERR=$?
		;;
	*.c)
		# compile a .c file
		"$SDCC" "$@" "$SRC" -o "$OBJ"
		ERR=$?
		;;
esac

# Deqing: For some reason my version of SDCC don't generate rel file, it creates o file directly, so I modified the SDCC command below
# copy the generated .rel files as an .o file to avoid recompiling the next time
# if OBJ is a .o file we copy back
if [[ ${OBJ%.o} != $OBJ ]]
then
	cp -a "${OBJ}" "${REL}"
fi

#check rel file size, if it is odd, add by 1 to align code
if [ -f ${REL} ]; then
    #check CSEG size
    CSEG_STR="$(grep -o '^A CSEG size [0-9A-F]\+' ${REL})"
    if [[ -z "$CSEG_STR" ]]; then
        >&2 echo "CSEG String not found in ${REL}"
    else
        CSEG_HEX_VAL="$(echo ${CSEG_STR} | grep -o '[^ ]*$')"
        CSEG_DEC_VAL="$(printf '%d' 0x${CSEG_HEX_VAL})"
        if [ $VERBOSE -gt 0 ]; then
            >&2 echo "CSEG of ${REL} is hex: ${CSEG_HEX_VAL}, dec:${CSEG_DEC_VAL}"
        fi
        if [ $((CSEG_DEC_VAL%2)) -eq 1 ]; then
            CSEG_ADDED_HEX_VAL="$(printf '%X' $((CSEG_DEC_VAL+1)))"
            if [ $VERBOSE -gt 0 ]; then
                >&2 echo "Change CSEG value from ${CSEG_HEX_VAL} to ${CSEG_ADDED_HEX_VAL}"
            fi
            if [[ $(uname) == "Darwin" ]]; then
				if [[ $(sed --version 2>/dev/null) != *GNU* ]]; then
					#IDE V1 uses /usr/bin/sed
					sed -i '' -e "s/${CSEG_STR}/A CSEG size ${CSEG_ADDED_HEX_VAL}/g" ${REL}
				else
					#IDE V2 uses /usr/local/bin/sed
					sed -i'' -e "s/${CSEG_STR}/A CSEG size ${CSEG_ADDED_HEX_VAL}/g" ${REL}
				fi
            else
                sed -i'' -e "s/${CSEG_STR}/A CSEG size ${CSEG_ADDED_HEX_VAL}/g" ${REL}
            fi
        fi
    fi
    #check GSINIT size with the same method
    GSINIT_STR="$(grep -o '^A GSINIT size [0-9A-F]\+' ${REL})"
    if [[ -z "$GSINIT_STR" ]]; then
        >&2 echo "GSINIT String not found in ${REL}"
    else
        GSINIT_HEX_VAL="$(echo ${GSINIT_STR} | grep -o '[^ ]*$')"
        GSINIT_DEC_VAL="$(printf '%d' 0x${GSINIT_HEX_VAL})"
        if [ $VERBOSE -gt 0 ]; then
            >&2 echo "GSINIT of ${REL} is hex: ${GSINIT_HEX_VAL}, dec:${GSINIT_DEC_VAL}"
        fi
        if [ $((GSINIT_DEC_VAL%2)) -eq 1 ]; then
            GSINIT_ADDED_HEX_VAL="$(printf '%X' $((GSINIT_DEC_VAL+1)))"
            if [ $VERBOSE -gt 0 ]; then
                >&2 echo "Change GSINIT value from ${GSINIT_HEX_VAL} to ${GSINIT_ADDED_HEX_VAL}"
            fi
            if [[ $(uname) == "Darwin" ]]; then
				if [[ $(sed --version 2>/dev/null) != *GNU* ]]; then
					#IDE V1 uses /usr/bin/sed
					sed -i '' -e "s/${GSINIT_STR}/A GSINIT size ${GSINIT_ADDED_HEX_VAL}/g" ${REL}
				else
					#IDE V2 uses /usr/local/bin/sed
					sed -i'' -e "s/${GSINIT_STR}/A GSINIT size ${GSINIT_ADDED_HEX_VAL}/g" ${REL}
				fi
            else
                sed -i'' -e "s/${GSINIT_STR}/A GSINIT size ${GSINIT_ADDED_HEX_VAL}/g" ${REL}
            fi
        fi
    fi
    #check if "A GSFINAL size 3" exists in main, the "ljmp __sdcc_program_startup"∂ is 3 bytes and takes GSFINAL
    if [ -n "$(echo ${REL} | grep -c main.c)" ]; then
        if [[ $(uname) == "Darwin" ]]; then
			if [[ $(sed --version 2>/dev/null) != *GNU* ]]; then
				#IDE V1 uses /usr/bin/sed
				sed -i '' -e "s/A GSFINAL size 3/A GSFINAL size 4/g" ${REL} 
			else
				#IDE V2 uses /usr/local/bin/sed
				sed -i'' -e "s/A GSFINAL size 3/A GSFINAL size 4/g" ${REL}
			fi
        else
            sed -i'' -e "s/A GSFINAL size 3/A GSFINAL size 4/g" ${REL}
        fi
    fi
fi
# propagate the sdcc exit code
exit $ERR
