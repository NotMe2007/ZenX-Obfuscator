import { CircleAlert } from "lucide-react"

import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"
import { cardFor } from "@/editor/explain"
import { lineAndColumn, type Problem } from "@/editor/problems"

interface ObfuscateGuardProps {
  /** The errors found; null closes the dialog. */
  problems: Problem[] | null
  source: string
  onClose: () => void
  onGoTo: (problem: Problem) => void
  onObfuscateAnyway: () => void
}

/** Shown when Obfuscate is pressed on a script with errors. */
export function ObfuscateGuard({ problems, source, onClose, onGoTo, onObfuscateAnyway }: ObfuscateGuardProps) {
  const shown = problems?.slice(0, 8) ?? []
  const hidden = (problems?.length ?? 0) - shown.length
  return (
    <Dialog open={problems !== null} onOpenChange={(open) => (open ? undefined : onClose())}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>Fix {problems?.length === 1 ? "this error" : "these errors"} first?</DialogTitle>
          <DialogDescription>
            The script has {problems?.length === 1 ? "an error" : `${problems?.length ?? 0} errors`}, so the obfuscated
            version would fail to load too.
          </DialogDescription>
        </DialogHeader>
        <ul className="space-y-2" data-testid="guard-problems">
          {shown.map((problem) => {
            const card = cardFor(problem)
            const { line } = lineAndColumn(source, problem.from)
            return (
              <li key={`${problem.code}-${problem.from}`} className="flex items-start gap-2 rounded-md border bg-background p-2 text-sm">
                <CircleAlert className="mt-0.5 size-4 shrink-0 text-destructive" aria-hidden="true" />
                <div className="min-w-0 flex-1">
                  <div className="font-medium">
                    Line {line}: {card.title}
                  </div>
                  <p className="text-muted-foreground">{card.meaning}</p>
                  <p className="text-muted-foreground">
                    <span className="font-medium text-foreground">Fix: </span>
                    {card.fix}
                  </p>
                </div>
                <Button size="sm" variant="outline" className="h-7 shrink-0 px-2 text-xs" onClick={() => onGoTo(problem)}>
                  Go to line
                </Button>
              </li>
            )
          })}
        </ul>
        {hidden > 0 ? <p className="text-xs text-muted-foreground">and {hidden} more</p> : null}
        <DialogFooter>
          <Button variant="outline" onClick={onObfuscateAnyway}>
            Obfuscate anyway
          </Button>
          <Button onClick={() => shown[0] && onGoTo(shown[0])}>Fix it</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
