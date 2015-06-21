PANDOC=pandoc
PANDOCFLAGS=--latex-engine=xelatex
MDOC = $(wildcard *.md)
PDF = $(MDOC:.md=.pdf)

%.pdf: %.md
	$(PANDOC) $< $(PANDOCFLAGS) -o $@

all: $(PDF)

.PHONY: all clean

clean:
	rm -f *.pdf

open: %.pdf
	open $<