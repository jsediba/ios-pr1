#!/bin/sh
export POSIXLY_CORRECT=yes
export LC_NUMERIC=en_US.UTF-8

#IOS Projekt 1.
#AUTHOR: Jakub Šediba, xsedib00@stud.fit.vutbr.cz

#Variables for filters
CMD=""
AFTER_DATETIME=""
BEFORE_DATETIME=""
TICKERS=""
WIDTH=""
LOGS=""
GZLOGS=""

show_help() {
    echo "NAME"
    echo "\ttradelog - analyze trading logs"
    echo "\nSYNOPSIS"
    echo "\ttradelog [-h|--help] [FILTER] [COMMAND] [LOG [LOG2 [...]]"
    echo "\nLOG FORMAT"
    echo "\t[DATETIME];[TICKER];[OPERATION];[PRICE PER UNIT];[CURRENCY];[AMMOUNT];[ID]"
    echo "\t2021-07-29 23:43:13;TSM;buy;667.90;USD;306;65fb53f6-7943-11eb-80cb-8c85906a186d"
    echo "\nFILTERS"
    echo "\t-a DATETIME\tInclude only actions performed after DATETIME."
    echo "\t-b DATETIME\tInclude only actions performed before DATETIME."
    echo "\t-t TICKER\tInclude only actions performed with listed TICKER.\n\t\t\tCan be used multiple times to track multiple TICKERs."
    echo "\t-w WIDTH\tSets the width of graphs. Has to be a positive integer."
    echo "\t-h / --help\tDisplays information about the script."
    echo "\nCOMMANDS"
    echo "\tlist-tick\tLists all tickers that exist in the log files sorted alphabetically."
    echo "\tprofit\t\tDisplays the total profit from the log files."
    echo "\tpos\t\tDisplays the ammounts of positions currently held for each ticker."
    echo "\tlast-price\tDisplays the most recent price for each ticker."
    echo "\thist-ord\tDisplays the histogram of transactions for each ticker."
    echo "\tgraph-pos\tDisplays the graph of values of currently held positions for each ticker.\n\t\t\tUses # for positive value and ! for negative value."
}


error_exit() {
    echo "Script was ran incorrectly. Use tradelog --help for informations about usage."
    exit 1
}


#A loop to parse the arguments
while [ "$#" -gt 0 ]; do
    case "$1" in
    list-tick | profit | pos | last-price | hist-ord | graph-pos)
        if [ "$CMD" = "" ]; then
            CMD=$1
        else 
            error_exit
        fi
        shift
        ;;
    -a)
        if [ "$#" -lt 2 ]; then
            error_exit
        fi
        shift
        if [ "$AFTER_DATETIME" = "" ]; then
            AFTER_DATETIME="$1"
        elif [ "$AFTER_DATETIME" \< "$1" ]; then
            AFTER_DATETIME="$1"
        fi
        shift
        ;;
    -b)
        if [ "$#" -lt 2 ]; then
            error_exit
        fi
        shift
        if [ "$BEFORE_DATETIME" = "" ]; then
            BEFORE_DATETIME="$1"
        elif [ "$BEFORE_DATETIME" \> "$1" ]; then
            BEFORE_DATETIME="$1"
        fi
        shift
        ;;
    -t)
        if [ "$#" -lt 2 ]; then
            error_exit
        fi
        shift
        if [ "$TICKERS" = "" ]; then
            TICKERS="$1"
        else
            TICKERS="$TICKERS\|$1"
        fi
        shift
        ;;
    -w)
        if [ "$WIDTH" != "" -o "$#" -lt 2 ]; then
            error_exit
        fi
        shift

        #Expansion of argument 1 with removal of numerals and comparison of result with 0
        #Checks if number is integer
        if [ -z "${1##*[!0-9]*}" ]; then
            error_exit
        elif [ "$1" -le 0 ]; then
            error_exit
        else
            WIDTH="$1"
        fi

        shift
        ;;
    -h | --help)
        show_help
        exit 0
        ;;
    *.gz)
        GZLOGS="$GZLOGS$1 "
        shift
        ;;
    *)
        LOGS="$LOGS$1 "
        shift
        ;;
    esac
done

#Variable which will include the final command
OUTPUT=""

#Adding the log reading and filtering to the command
if [ "$LOGS" != "" ]; then
    OUTPUT="cat $LOGS"
fi

if [ "$GZLOGS" != "" ]; then
    if [ "$OUTPUT" = "" ]; then
        OUTPUT="gzip -d -c $GZLOGS"
    else
        OUTPUT="$OUTPUT| gzip -d -c $GZLOGS"
    fi
fi

if [ "$OUTPUT" = "" ]; then
    OUTPUT="cat "
fi

#Filtering out multiple occurances of the same action. In case of running with the same logfile in multiple arguments 
OUTPUT="$OUTPUT| sort -u "

#Adding the filters.
if [ "$TICKERS" != "" ]; then
    OUTPUT="$OUTPUT| grep '^.*;\($TICKERS\);'"
fi

if [ "$AFTER_DATETIME" != "" ]; then
    OUTPUT="$OUTPUT| awk -F ';' '{if (\$1 > \"$AFTER_DATETIME\") {print \$0}}' "
fi

if [ "$BEFORE_DATETIME" != "" ]; then
    OUTPUT="$OUTPUT| awk -F ';' '{if (\$1 < \"$BEFORE_DATETIME\") {print \$0}}' "
fi

#Command implementation
if [ "$CMD" = "list-tick" ]; then
    OUTPUT="$OUTPUT| awk -F ';' '{print \$2}' | sort -u "
fi

if [ "$CMD" = "profit" ]; then
    OUTPUT="$OUTPUT| awk -F ';' -v sum=0 \
    '{if(\$3 == \"sell\") {sum+=\$4*\$6} 
    else if (\$3 == \"buy\") {sum-=\$4*\$6}} 
    END {printf \"%.2f\n\", sum}'"
fi

if [ "$CMD" = "pos" ]; then
    OUTPUT="$OUTPUT| awk -F ';' -v max_len=0
    '{
    if(\$3 == \"sell\") 
        {count[\$2]-=\$6} 
    else if (\$3 == \"buy\") 
        {count[\$2]+=\$6};
    {last_price[\$2]=\$4}
    }
    END {
        {for(indx in count)
            {
                count[indx]=sprintf(\"%.2f\", count[indx]*last_price[indx]);
                {if(length(count[indx])>max_len) {max_len=length(count[indx])}}
            }
        };
        {for(indx in count) 
            {printf \"%-10s:%*s\n\", indx, max_len+1, count[indx]}}
    }' "
    OUTPUT="$OUTPUT| sort -t ':' -k 2,2 -n -r "
fi

if [ "$CMD" = "last-price" ]; then
    OUTPUT="$OUTPUT| awk -F ';' -v max_len=0
    '{last_price[\$2]=\$4}
    END {
        {for(indx in last_price)
            {
                if(length(last_price[indx])>max_len) {max_len=length(last_price[indx])}
            }
        };
        {for(indx in last_price) 
            {printf \"%-10s:%*s\n\", indx, max_len+1, last_price[indx]}}
    }' "
    OUTPUT="$OUTPUT| sort -t ':' "
fi

if [ "$WIDTH" = "" ]; then
    if [ "$CMD" = "hist-ord" ]; then
        OUTPUT="$OUTPUT| awk -F ';'
        '{count[\$2]+=1}
        END {
            {for(indx in count)
                {
                    printf \"%-10s:\", indx;
                    if(count[indx]!=0)
                    {
                        printf \" \"
                    };
                    for(i=count[indx];i>0;i--)
                    {
                        printf \"#\"
                    };
                    printf \"\n\"
                }
            }
        }' "
        OUTPUT="$OUTPUT| sort "

    elif [ "$CMD" = "graph-pos" ]; then
        OUTPUT="$OUTPUT| awk -F ';'
        '{
            if(\$3 == \"sell\") 
            {count[\$2]-=\$6} 
            else if (\$3 == \"buy\") 
            {count[\$2]+=\$6};
            {last_price[\$2]=\$4}
        }
        END {
            {for(indx in count)
                {
                    printf \"%-10s:\", indx;
                    if(int((count[indx]*last_price[indx])/1000)!=0)
                    {
                        printf \" \"
                    };
                    if(count[indx]>0)
                    {
                        for(i=int((count[indx]*last_price[indx])/1000);i>0;i--)
                        {
                            printf \"#\"
                        }
                    } 
                    else 
                    {
                        for(i=int((count[indx]*last_price[indx])/1000);i<0;i++)
                        {
                            printf \"!\"
                        }   
                    };
                    printf \"\n\"
                }
            }
        }' "
        OUTPUT="$OUTPUT| sort "

    fi
else
    if [ "$CMD" = "hist-ord" ]; then
        OUTPUT="$OUTPUT| awk -F ';' -v max_num=0
        '{count[\$2]+=1}
        END {
            {for(indx in count)
                {
                    if(count[indx]>max_num) {max_num=count[indx]}
                }
            };
            {for(indx in count)
                {
                    printf \"%-10s:\", indx;
                    if(int(count[indx]/(max_num/$WIDTH))!=0)
                    {
                        printf \" \"
                    };
                    for(i=int(count[indx]/(max_num/$WIDTH));i>0;i--)
                    {
                        printf \"#\"
                    }
                    printf \"\n\"
                }
            }
        }' "
        OUTPUT="$OUTPUT| sort "
    
    elif [ "$CMD" = "graph-pos" ]; then
        OUTPUT="$OUTPUT| awk -F ';' -v max_num=0 -v min_num=0
        '{
            if(\$3 == \"sell\") 
            {count[\$2]-=\$6} 
            else if (\$3 == \"buy\") 
            {count[\$2]+=\$6};
            {last_price[\$2]=\$4}
        }
        END {
            {for(indx in count)
                {
                    if(count[indx]*last_price[indx]>max_num) {max_num=count[indx]*last_price[indx]}
                    if(count[indx]*last_price[indx]<min_num) {min_num=count[indx]*last_price[indx]}
                };
                if(min_num*-1>max_num) {max_num=min_num*-1}
            };
            {for(indx in count)
                {
                    printf \"%-10s:\", indx;;
                    if(int((count[indx]*last_price[indx])/(max_num/$WIDTH))!=0)
                    {
                        printf \" \"
                    };
                    if(count[indx]>0)
                    {
                        for(i=int((count[indx]*last_price[indx])/(max_num/$WIDTH));i>0;i--)
                        {
                            printf \"#\"
                        }
                    } 
                    else 
                    {
                        for(i=int((count[indx]*last_price[indx])/(max_num/$WIDTH));i<0;i++)
                        {
                            printf \"!\"
                        }   
                    };
                    printf \"\n\"
                }
            }
        }' "
        OUTPUT="$OUTPUT| sort "
    fi
fi

eval $OUTPUT
