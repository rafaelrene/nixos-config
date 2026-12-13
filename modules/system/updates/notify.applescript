on run argv
    if item 2 of argv is "success" then
        display notification (item 3 of argv) with title (item 1 of argv)
    else
        set outcome to "Failed"
        if item 2 of argv is "attention" then set outcome to "Password required"
        display notification (item 3 of argv) with title (item 1 of argv) subtitle outcome
    end if
end run
