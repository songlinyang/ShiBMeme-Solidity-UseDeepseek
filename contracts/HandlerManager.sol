// SPDX-License-Identifier: MIT
pragma solidity ^0.8;
// import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ITaxHandler} from "./interfaces/ITaxHandler.sol";
import {ITreasuryHandler} from "./interfaces/ITreasuryHandler.sol";
import {ITradingRestric} from "./interfaces/ITradingRestric.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IHandlerManager} from "./interfaces/IHandlerManager.sol";
import "hardhat/console.sol";

contract HandlerManager is IHandlerManager, Ownable {
    // 处理器合约
    ITaxHandler public taxHandler;
    ITreasuryHandler public treasuryHandler;
    ITradingRestric public tradingRestric;
    mapping(address => bool) public authorizedContracts;
    // 处理器类型枚举
    enum HandlerType { Tax, Treasury, TradingRestriction }

    // 事件
    event TaxHandlerChanged(address indexed oldHandler, address indexed newHandler);
    event TreasuryHandlerChanged(address indexed oldHandler, address indexed newHandler);
    event TradingRestricChanged(address indexed oldHandler, address indexed newHandler);
    event HandlerChanged(HandlerType indexed handlerType, address indexed oldHandler, address indexed newHandler);

    constructor() Ownable(msg.sender) {}
    modifier onlyAuthorized() {
        require(authorizedContracts[msg.sender] || msg.sender == owner(), "Not authorized");
        _;
    }
    // 授权合约管理函数
    function authorizeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = true;
    }
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = false;
    }
    // 处理器设置函数
    function setTaxHandler(address newHandler) external {
        _setHandler(HandlerType.Tax, newHandler);
    }

    function setTreasuryHandler(address newHandler) external  {
        _setHandler(HandlerType.Treasury, newHandler);
    }

    function setTradingRestric(address newHandler) external  {
        _setHandler(HandlerType.TradingRestriction, newHandler);
    }

    // 批量设置处理器
    function setHandlers(
        address taxHandlerAddress,
        address treasuryHandlerAddress,
        address tradingRestricAddress
    ) external {
        console.log("setHandlers start:");
        // Allow token contract to set handlers
        require(msg.sender == owner() || msg.sender == address(this), "Not authorized");
        if (taxHandlerAddress != address(0)) {
            _setHandler(HandlerType.Tax, taxHandlerAddress);
        }
        if (treasuryHandlerAddress != address(0)) {
            _setHandler(HandlerType.Treasury, treasuryHandlerAddress);
        }
        if (tradingRestricAddress != address(0)) {
            _setHandler(HandlerType.TradingRestriction, tradingRestricAddress);
        }
        console.log("setHandlers end:");
    }

    // 配置管理函数
    function setTaxConfig(
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet,
        bool _taxEnabled
    ) external  onlyAuthorized{
        require(address(taxHandler) != address(0), "Tax handler not set1");
        console.log("setTaxConfig called:");
        taxHandler.setTaxConfig(_buyTax, _sellTax, _transferTax, _taxWallet, _taxEnabled);
        console.log("setTaxConfig called end:");
    }

    function setTradeLimits(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) external  onlyAuthorized{
        require(address(tradingRestric) != address(0), "Trading restriction handler not set");
        tradingRestric.setTradeLimits(_maxTxAmount, _maxWalletAmount, _dailySellLimit, _limitsEnabled);
    }

    function setLiquidityConfig(
        uint256 _liquidityFee,
        address _liquidityWallet,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) external  {
        require(address(treasuryHandler) != address(0), "Treasury handler not set");
        treasuryHandler.setLiquidityConfig(_liquidityFee, _liquidityWallet, _autoLiquidityEnabled, _minTokensForLiquidity);
    }

    function excludeFromFee(address account, bool excluded) external onlyAuthorized{
        require(address(taxHandler) != address(0), "Tax handler not set2");
        taxHandler.setExcludedFromFee(account, excluded);
    }

    function setWhitelist(address account, bool whitelisted) external onlyAuthorized {
        require(address(tradingRestric) != address(0), "Trading restriction handler not set");
        tradingRestric.setWhitelist(account, whitelisted);
    }

    function setBlacklist(address account, bool blacklisted) external onlyAuthorized {
        require(address(tradingRestric) != address(0), "Trading restriction handler not set");
        tradingRestric.setBlacklist(account, blacklisted);
    }

    function setLiquidityProvider(address account, bool isLp) external onlyAuthorized  {
        require(address(taxHandler) != address(0), "Tax handler not set3");
        require(address(treasuryHandler) != address(0), "Treasury handler not set");
        require(address(tradingRestric) != address(0), "Trading restriction handler not set");
        
        // 设置LP状态到所有处理器
        taxHandler.setExcludedFromFee(account, isLp);
        treasuryHandler.setLiquidityProvider(account, isLp);
        tradingRestric.setWhitelist(account, isLp);
    }

    // 查询函数
    function getTaxConfig() external view returns (ITaxHandler.TaxInfo memory) {
        return taxHandler.getTaxConfig();
    }

    function getLiquidityConfig() external view returns (ITreasuryHandler.LiquidityConfig memory) {
        return treasuryHandler.getLiquidityConfig();
    }

    function getLiquidityInfo() external view returns (ITreasuryHandler.LiquidityInfo memory) {
        return treasuryHandler.getLiquidityInfo();
    }

    function getTradeLimit() external view returns (ITradingRestric.TradeLimit memory) {
        return tradingRestric.getTradeLimit();
    }

    function getAccountTradeData(address account) external view returns (
        uint256 lastSellTime,
        uint256 dailySellAmount,
        uint256 dailyTxCount,
        uint256 lastTxTime
    ) {
        return tradingRestric.getAccountTradeData(account);
    }

    // 核心业务函数 - 供主合约调用
    function calculateTax(address from, address to, uint256 amount) external view returns (uint256) {
        if (address(taxHandler) == address(0) || address(treasuryHandler) == address(0)) {
            return 0;
        }
        
        ITreasuryHandler.LiquidityInfo memory liquidityInfo = treasuryHandler.getLiquidityInfo();
        return taxHandler.calculateTax(from, to, amount, liquidityInfo.uniswapPair);
    }

    function distributeTax(uint256 taxAmount) external {
        if (taxAmount > 0 && address(taxHandler) != address(0)) {
            taxHandler.distributeTax(taxAmount);
        }
    }

    function validateTradeLimits(address from, address to, uint256 amount, uint256 balanceOfTo) external {
        if (address(tradingRestric) == address(0) || address(treasuryHandler) == address(0)) {
            return;
        }

        ITreasuryHandler.LiquidityInfo memory liquidityInfo = treasuryHandler.getLiquidityInfo();
        tradingRestric.validateTradeLimits(from, to, amount, liquidityInfo.uniswapPair, balanceOfTo);
    }

    function addLiquidity(uint256 tokenAmount, uint256 ethAmount) external  {
        require(address(treasuryHandler) != address(0), "Treasury handler not set");
        treasuryHandler.addLiquidity(tokenAmount, ethAmount);
    }

    function removeLiquidity(uint256 liquidity) external  {
        require(address(treasuryHandler) != address(0), "Treasury handler not set");
        treasuryHandler.removeLiquidity(liquidity);
    }

    function autoAddLiquidity(uint256 tokenAmount) external {
        if (address(treasuryHandler) == address(0)) return;
        treasuryHandler.autoAddLiquidity(tokenAmount);
    }

    function shouldAutoAddLiquidity(address to, uint256 taxAmount) external view returns (bool, uint256) {
        if (address(treasuryHandler) == address(0)) {
            return (false, 0);
        }

        ITreasuryHandler.LiquidityInfo memory liquidityInfo = treasuryHandler.getLiquidityInfo();
        ITreasuryHandler.LiquidityConfig memory liquidityConfig = treasuryHandler.getLiquidityConfig();
        
        if (to == liquidityInfo.uniswapPair) {
            return (true, taxAmount * liquidityConfig.liquidityFee / 10000);
        }
        return (false, 0);
    }

    // 内部函数：统一设置处理器
    function _setHandler(HandlerType handlerType, address newHandler) internal {
        require(newHandler != address(0), "Handler cannot be zero address");
        
        address oldHandler;
        
        if (handlerType == HandlerType.Tax) {
            oldHandler = address(taxHandler);
            taxHandler = ITaxHandler(newHandler);
            emit TaxHandlerChanged(oldHandler, newHandler);
        } else if (handlerType == HandlerType.Treasury) {
            oldHandler = address(treasuryHandler);
            treasuryHandler = ITreasuryHandler(newHandler);
            emit TreasuryHandlerChanged(oldHandler, newHandler);
        } else if (handlerType == HandlerType.TradingRestriction) {
            oldHandler = address(tradingRestric);
            tradingRestric = ITradingRestric(newHandler);
            emit TradingRestricChanged(oldHandler, newHandler);
        }
        
        emit HandlerChanged(handlerType, oldHandler, newHandler);
    }
}
