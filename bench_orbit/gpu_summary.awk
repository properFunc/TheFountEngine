BEGIN { FS = "," }
NF == 5 && NR > 1 {
    name = $1
    total = $4 + $5
    samples[name]++
    pack[name] += $5
    combined[name] += total
    if ($5 > peak[name]) peak[name] = $5
    if (total > worst[name]) worst[name] = total
}
END {
    for (name in samples) {
        if (samples[name] != 40) exit 1
        print name, pack[name]/4e7, peak[name]/1e6, combined[name]/4e7, worst[name]/1e6
    }
}
