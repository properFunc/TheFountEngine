BEGIN { FS = "," }
NR == 1 || NF == 0 { next }
{
    key = $1 "," $2 "," $3
    if (NF != 6 || $4 != count[key]+1 || $5 <= 0) exit 1
    if (!count[key]) {
        order[++cases] = key
        checksum[key] = $6
    }
    if (checksum[key] != $6) exit 1
    count[key]++
    total[key] += $5
    if ($5 > worst[key]) worst[key] = $5
}
END {
    if (cases != 18) exit 1
    print "type,policy,overflow,mean_ms,max_ms"
    for (index_number = 1; index_number <= cases; index_number++) {
        key = order[index_number]
        if (count[key] != 40) exit 1
        printf "%s,%.3f,%.3f\n", key, total[key]/40000000, worst[key]/1000000
    }
}
