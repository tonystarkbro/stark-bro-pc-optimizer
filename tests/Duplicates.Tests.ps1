BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../src/StarkOptimizer.psm1') -Force
}

Describe 'Duplicate-file review' {
    BeforeEach {
        $fixture = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $nested = Join-Path $fixture 'nested'
        [void][IO.Directory]::CreateDirectory($nested)
        [IO.File]::WriteAllText((Join-Path $fixture 'a.txt'), 'same data')
        [IO.File]::WriteAllText((Join-Path $nested 'b.dat'), 'same data')
        [IO.File]::WriteAllText((Join-Path $nested 'c.txt'), 'else data')
        [IO.File]::WriteAllText((Join-Path $fixture 'empty.txt'), '')
    }

    It 'groups matching bytes under different names but excludes different bytes' {
        $plan = Get-StarkDuplicatePlan -Root $fixture
        $plan.GroupCount | Should -Be 1
        $plan.Rows.Count | Should -Be 2
        @($plan.Rows | ForEach-Object { Split-Path $_.Path -Leaf }) | Should -Be @('a.txt','b.dat')
    }

    It 'supports an empty shortlist and never removes a shortlisted file' {
        $plan = Get-StarkDuplicatePlan -Root $fixture
        @(Select-StarkDuplicateCandidate -Plan $plan -InputText '').Count | Should -Be 0
        $selected = @(Select-StarkDuplicateCandidate -Plan $plan -InputText '1,1')
        $selected.Count | Should -Be 1
        [IO.File]::Exists($selected[0].Path) | Should -BeTrue
    }

    It 'rejects all copies and rejects unknown file numbers' {
        $plan = Get-StarkDuplicatePlan -Root $fixture
        { Select-StarkDuplicateCandidate -Plan $plan -InputText '1,2' } | Should -Throw '*at least one*'
        { Select-StarkDuplicateCandidate -Plan $plan -InputText '99' } | Should -Throw '*displayed file numbers*'
    }

    It 'reports when an entry or hashing limit makes the results partial' {
        (Get-StarkDuplicatePlan -Root $fixture -MaxEntries 1).Limited | Should -BeTrue
        (Get-StarkDuplicatePlan -Root $fixture -MaxHashBytes 1).Limited | Should -BeTrue
    }

    It 'automatically compares matches across its discovered roots' {
        $other = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($other)
        [IO.File]::WriteAllText((Join-Path $fixture 'left.bin'), 'across roots')
        [IO.File]::WriteAllText((Join-Path $other 'right.bin'), 'across roots')
        InModuleScope StarkOptimizer -Parameters @{ Left = $fixture; Right = $other } {
            param($Left,$Right)
            Mock Get-StarkFixedDriveRoot { $Left; $Right }
            $auto = Get-StarkDuplicatePlan
            $auto.Roots | Should -Be @($Left,$Right)
            $group = @($auto.Rows | Where-Object Path -like '*right.bin')[0].Group
            @($auto.Rows | Where-Object Group -eq $group).Count | Should -Be 2
        }
    }

    It 'excludes system binaries and alternate Windows directories' {
        $system = Join-Path $fixture 'Windows.fixture'
        [void][IO.Directory]::CreateDirectory($system)
        [IO.File]::WriteAllText((Join-Path $system 'protected.dll'), 'same data')
        (Get-StarkDuplicatePlan -Root $fixture).Rows.Count | Should -Be 2
        InModuleScope StarkOptimizer {
            Test-StarkExcludedFolder -Path 'D:\Windows\System32' | Should -BeTrue
            Test-StarkExcludedFolder -Path 'D:\Windows.old\Users' | Should -BeTrue
            Test-StarkExcludedFolder -Path 'D:\Users\Someone\AppData\Local' | Should -BeTrue
        }
    }

    It 'excludes custom VM and Organizer workspace folders including explicit child roots' {
        $vm = Join-Path $fixture 'custom-vm'
        $library = Join-Path $fixture 'custom-library'
        $nestedLibrary = Join-Path $library 'Photos'
        foreach ($directory in $vm,$nestedLibrary,(Join-Path $library '.organizer')) {
            [void][IO.Directory]::CreateDirectory($directory)
        }
        [IO.File]::WriteAllText((Join-Path $vm 'guest.vbox'), '<test />')
        [IO.File]::WriteAllText((Join-Path $vm 'guest-note.txt'), 'same data')
        [IO.File]::WriteAllText((Join-Path $nestedLibrary 'active-photo.txt'), 'same data')
        $plan = Get-StarkDuplicatePlan -Root $fixture
        $plan.Rows.Count | Should -Be 2
        $plan.SkippedEntries | Should -BeGreaterOrEqual 2
        { Get-StarkDuplicatePlan -Root $nestedLibrary } | Should -Throw '*Organizer workspace*'
    }

    It 'excludes a file another process could be using if an open handle is present' {
        $locked = Join-Path $fixture 'locked.txt'
        [IO.File]::WriteAllText($locked, 'same data')
        $handle = [IO.File]::Open($locked, 'Open', 'Read', 'Read')
        try {
            $plan = Get-StarkDuplicatePlan -Root $fixture
            $plan.Rows.Count | Should -Be 2
            $plan.UnreadableCount | Should -BeGreaterOrEqual 1
        } finally {
            $handle.Dispose()
        }
    }

    It 'excludes user-protected folders and rejects an explicit scan inside them' {
        $protected = Join-Path $fixture 'keep'
        $protectedChild = Join-Path $protected 'subfolder'
        [void][IO.Directory]::CreateDirectory($protectedChild)
        [IO.File]::WriteAllText((Join-Path $protectedChild 'copy.txt'), 'same data')
        (Get-StarkDuplicatePlan -Root $fixture -ProtectFolder $protected).Rows.Count | Should -Be 2
        { Get-StarkDuplicatePlan -Root $protectedChild -ProtectFolder $protected } |
            Should -Throw '*selected folder is protected*'
    }

    It 'skips both Git worktrees and ordinary checkout folders' {
        $worktree = Join-Path $fixture 'worktree'
        $repo = Join-Path $fixture 'checkout'
        [void][IO.Directory]::CreateDirectory($worktree)
        [void][IO.Directory]::CreateDirectory((Join-Path $repo '.git'))
        [IO.File]::WriteAllText((Join-Path $worktree '.git'), 'gitdir: fixture')
        [IO.File]::WriteAllText((Join-Path $worktree 'worktree.txt'), 'same data')
        [IO.File]::WriteAllText((Join-Path $repo 'checkout.txt'), 'same data')
        (Get-StarkDuplicatePlan -Root $fixture).Rows.Count | Should -Be 2
    }

    It 'rejects a drive root before enumeration' {
        { Get-StarkDuplicatePlan -Root ([IO.Path]::GetPathRoot($fixture)) } | Should -Throw '*scan the fixed drives*'
    }
}
