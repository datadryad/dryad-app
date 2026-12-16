'use strict';

class Treegrid {
  constructor(treegrid) {
    this.treegrid = treegrid
    // tabbing elements
    this.treegrid.querySelectorAll('tr[tabindex], td[tabindex], *[role="row"][tabindex], *[role="gridcell][tabindex]').forEach(el => el.addEventListener('keydown', this.keyPressed.bind(this)))
    // clicking elements
    this.treegrid.querySelectorAll('tr[aria-expanded] > td:first-child, td.aria-expanded, *[role="row"][aria-expanded] > *[role="gridcell"]:first-child, *[role="gridcell"][aria-expanded]').forEach(ex => ex.addEventListener('click', this.expand.bind(this)))
  }
  expand(e) {
    const t = e.target
    const group = t.closest('tbody, *[role="rowgroup"]')
    const expander = t.closest('*[aria-expanded]')
    const rows = group.querySelectorAll('tr, *[role="row"]')
    rows.forEach(row => {
      if (row.hasAttribute('aria-expanded') || row.querySelector('*[aria-expanded]')) return
      row.toggleAttribute('hidden')
    })
    this.treegrid.querySelectorAll('*[tabindex]').forEach(t => t.tabIndex = '-1')
    expander.tabIndex = 0;
    expander.focus();
    expander.setAttribute('aria-expanded', expander.getAttribute('aria-expanded') != 'true') 
  }
  selectCell(t) {
    const interactable = t.querySelector('*[tabindex]')
    if (interactable) {
      interactable.tabIndex = 0
      interactable.focus()
    } else {
      t.tabIndex = 0
      t.focus()
    }
  }
  keyPressed(e) {
    let t = e.target
    if (t.parentElement.getAttribute('role') == 'gridcell') {
      t.tabIndex = -1
      t = t.parentElement
    }
    const tree = Array.from(this.treegrid.querySelectorAll('tbody tr:not([hidden])'))
    const row = t.closest('tr, *[role="row"]')
    const cells = Array.from(row.children)    
    const rowNum = tree.indexOf(row)
    const cellNum = cells.indexOf(t)
    const parent = t.closest('tbody, *[role="rowgroup"]')?.querySelector(`[aria-level="${t.getAttribute('aria-level') - 1}"]`)
    switch (e.key) {
      case 'Enter':
        if (t == row.firstChild) {
          this.expand(e)
        }
        break
      case 'ArrowRight':
        if (t == row) {
          if (t.getAttribute('aria-expanded') == 'false') {
            this.expand(e)
          } else {
            t.firstElementChild.tabIndex = 0
            t.firstElementChild.focus()
          }
        } else {
          if (t.nextElementSibling) {
            t.removeAttribute('tabindex')
            this.selectCell(t.nextElementSibling)
          } else {
            this.selectCell(t)
          }
        }
        break
      case 'ArrowLeft':
        if (t == row) {
          if (t.getAttribute('aria-expanded') == 'true') {
            this.expand(e)
          } else if (parent) {
            t.tabIndex = '-1'
            parent.tabIndex = 0
            parent.focus()
          }
        } else {
          if (t.previousElementSibling) {
            t.removeAttribute('tabindex')
            this.selectCell(t.previousElementSibling)
          } else {
            this.selectCell(t)
          }
        }
        break
      case 'ArrowDown':
        if (rowNum < tree.length - 1) {
          if (t == row) {
            t.tabIndex = '-1'
            tree[rowNum + 1].tabIndex = 0
            tree[rowNum + 1].focus()
          } else {
            t.removeAttribute('tabindex')
            row.tabIndex = '-1'
            tree[rowNum + 1].tabIndex = 0
            this.selectCell(tree[rowNum + 1].children[cellNum])
          }
        } else if (t != row) {
          this.selectCell(t)
        }
        break
      case 'ArrowUp':
        if (rowNum > 0) {
          if (t == row) {
            t.tabIndex = '-1'
            tree[rowNum - 1].tabIndex = 0
            tree[rowNum - 1].focus()
          } else {
            t.removeAttribute('tabindex')
            row.tabIndex = '-1'
            tree[rowNum - 1].tabIndex = 0
            this.selectCell(tree[rowNum - 1].children[cellNum])
          }
        } else if (t != row) {
          this.selectCell(t)
        }
        break
      case 'Home': case 'PageUp':
        e.preventDefault();
        if (t == row) {
          t.tabIndex = '-1'
          tree[0].tabIndex = 0
          tree[0].focus()
        } else {
          t.removeAttribute('tabindex')
          row.tabIndex = '-1'
          tree[0].tabIndex = 0
          this.selectCell(tree[0].children[cellNum])
        }
        break
      case 'End': case 'PageDown':
        e.preventDefault();
        if (t == row) {
          t.tabIndex = '-1'
          tree[tree.length - 1].tabIndex = 0
          tree[tree.length - 1].focus()
        } else {
          t.removeAttribute('tabindex')
          row.tabIndex = '-1'
          tree[tree.length - 1].tabIndex = 0
          this.selectCell(tree[tree.length - 1].children[cellNum])
        }
        break
      default:
        break
    }
  }
}